package server_test

import (
	"bytes"
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/json"
	"io"
	"log"
	"math/big"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	_ "github.com/jackc/pgx/v5/stdlib"
	"github.com/pressly/goose/v3"
	"github.com/redis/go-redis/v9"
	"github.com/testcontainers/testcontainers-go"
	tcpostgres "github.com/testcontainers/testcontainers-go/modules/postgres"
	tcredis "github.com/testcontainers/testcontainers-go/modules/redis"
	"google.golang.org/api/option"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/server"
	"github.com/asmipulgam/ForkCast/migrations"
	"github.com/asmipulgam/ForkCast/seed"
)

const clientID = "test-client-id"

var (
	db     *pgxpool.Pool
	rdb    *redis.Client
	jwtKey = []byte("test-key-that-is-at-least-32-chars!!")
	google *rsa.PrivateKey
)

func TestMain(m *testing.M) {
	code, err := setup(m)
	if err != nil {
		log.Fatal(err)
	}
	os.Exit(code)
}

// setup starts a real Postgres and Redis, and proves the migrations can go up,
// down and up again, and that the seed can run twice.
func setup(m *testing.M) (int, error) {
	ctx := context.Background()
	pg, err := tcpostgres.Run(ctx, "postgres:17.6-alpine", tcpostgres.BasicWaitStrategies())
	defer testcontainers.TerminateContainer(pg)
	if err != nil {
		return 0, err
	}
	rd, err := tcredis.Run(ctx, "redis:8.2.2-alpine")
	defer testcontainers.TerminateContainer(rd)
	if err != nil {
		return 0, err
	}
	dsn, err := pg.ConnectionString(ctx, "sslmode=disable")
	if err != nil {
		return 0, err
	}
	std, err := sql.Open("pgx", dsn)
	if err != nil {
		return 0, err
	}
	defer std.Close()
	goose.SetBaseFS(migrations.FS)
	if err := goose.SetDialect("postgres"); err != nil {
		return 0, err
	}
	for _, step := range []func(*sql.DB, string, ...goose.OptionsFunc) error{goose.Up, goose.Reset, goose.Up} {
		if err := step(std, "."); err != nil {
			return 0, err
		}
	}
	for range 2 {
		if _, err := std.Exec(seed.SQL + "\n" + seed.DiningHoursSQL); err != nil {
			return 0, err
		}
	}
	if db, err = pgxpool.New(ctx, dsn); err != nil {
		return 0, err
	}
	defer db.Close()
	uri, err := rd.ConnectionString(ctx)
	if err != nil {
		return 0, err
	}
	opts, err := redis.ParseURL(uri)
	if err != nil {
		return 0, err
	}
	rdb = redis.NewClient(opts)
	defer rdb.Close()
	if google, err = rsa.GenerateKey(rand.Reader, 2048); err != nil {
		return 0, err
	}
	return m.Run(), nil
}

// fakeGoogle answers the public-key request with our test key, so the real
// verification code runs without contacting Google.
type fakeGoogle struct{}

func (fakeGoogle) RoundTrip(*http.Request) (*http.Response, error) {
	b64 := base64.RawURLEncoding
	body, _ := json.Marshal(map[string]any{"keys": []map[string]string{{
		"kid": "test", "kty": "RSA", "alg": "RS256", "use": "sig",
		"n": b64.EncodeToString(google.N.Bytes()),
		"e": b64.EncodeToString(big.NewInt(int64(google.E)).Bytes()),
	}}})
	return &http.Response{StatusCode: 200, Header: http.Header{}, Body: io.NopCloser(bytes.NewReader(body))}, nil
}

func googleToken(t *testing.T, key *rsa.PrivateKey, change map[string]any) string {
	t.Helper()
	c := map[string]any{
		"iss": "https://accounts.google.com", "aud": clientID, "sub": t.Name(),
		"email": "s@example.com", "name": "Sam Student",
		"iat": time.Now().Unix(), "exp": time.Now().Add(time.Hour).Unix(),
	}
	for k, v := range change {
		c[k] = v
	}
	part := func(v any) string {
		b, _ := json.Marshal(v)
		return base64.RawURLEncoding.EncodeToString(b)
	}
	s := part(map[string]string{"alg": "RS256", "kid": "test", "typ": "JWT"}) + "." + part(c)
	h := sha256.Sum256([]byte(s))
	sig, err := rsa.SignPKCS1v15(rand.Reader, key, crypto.SHA256, h[:])
	if err != nil {
		t.Fatal(err)
	}
	return s + "." + base64.RawURLEncoding.EncodeToString(sig)
}

type api struct {
	t *testing.T
	h http.Handler
}

func newAPI(t *testing.T, change func(*server.Options)) api {
	t.Helper()
	if err := rdb.FlushDB(t.Context()).Err(); err != nil {
		t.Fatal(err)
	}
	g, err := auth.NewGoogleVerifier(t.Context(), clientID,
		option.WithHTTPClient(&http.Client{Transport: fakeGoogle{}}))
	if err != nil {
		t.Fatal(err)
	}
	o := server.Options{DB: db, Redis: rdb, Google: g, JWTKey: jwtKey, AuthPerIP: 1000, PerUser: 1000}
	if change != nil {
		change(&o)
	}
	return api{t, server.New(o)}
}

type session struct {
	Access  string `json:"access_token"`
	Refresh string `json:"refresh_token"`
	User    struct{ ID, Role string }
}

// call sends a request, checks the status, and decodes the answer into out.
func (a api) call(method, path, access, body string, want int, out any) {
	a.t.Helper()
	r := httptest.NewRequest(method, "/api/v1"+path, strings.NewReader(body))
	if access != "" {
		r.Header.Set("Authorization", "Bearer "+access)
	}
	w := httptest.NewRecorder()
	a.h.ServeHTTP(w, r)
	if w.Code != want {
		a.t.Fatalf("%s %s: got %d, want %d: %s", method, path, w.Code, want, w.Body)
	}
	if want >= 400 {
		var e struct{ Error, Message string }
		if json.Unmarshal(w.Body.Bytes(), &e) != nil || e.Error == "" || e.Message == "" {
			a.t.Fatalf("%s %s: bad error shape: %s", method, path, w.Body)
		}
	}
	if out != nil {
		if err := json.Unmarshal(w.Body.Bytes(), out); err != nil {
			a.t.Fatal(err)
		}
	}
}

func (a api) signIn(sub string) (s session) {
	a.t.Helper()
	tok := googleToken(a.t, google, map[string]any{"sub": sub})
	a.call("POST", "/auth/google", "", `{"id_token":"`+tok+`"}`, 200, &s)
	return s
}

func (a api) refresh(token string, want int) (s session) {
	a.t.Helper()
	a.call("POST", "/auth/refresh", "", `{"refresh_token":"`+token+`"}`, want, &s)
	return s
}

func TestGoogleTokens(t *testing.T) {
	a := newAPI(t, nil)
	other, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	for name, tok := range map[string]string{
		"expired":        googleToken(t, google, map[string]any{"exp": time.Now().Add(-time.Hour).Unix()}),
		"wrong audience": googleToken(t, google, map[string]any{"aud": "someone-else"}),
		"wrong issuer":   googleToken(t, google, map[string]any{"iss": "https://evil.example"}),
		"wrong key":      googleToken(t, other, nil),
		"garbage":        "abc",
		"empty":          "",
	} {
		t.Run(name, func(t *testing.T) {
			api{t, a.h}.call("POST", "/auth/google", "", `{"id_token":"`+tok+`"}`, 401, nil)
		})
	}
	if first, again := a.signIn("same"), a.signIn("same"); first.User.ID != again.User.ID {
		t.Error("signing in twice made two users")
	}
}

func TestAccessTokens(t *testing.T) {
	a := newAPI(t, nil)
	id := a.signIn(t.Name()).User.ID
	sign := func(m jwt.SigningMethod, key any, exp time.Time) string {
		s, err := jwt.NewWithClaims(m, jwt.MapClaims{"iss": "forkcast", "sub": id, "role": "admin", "exp": exp.Unix()}).SignedString(key)
		if err != nil {
			t.Fatal(err)
		}
		return s
	}
	soon := time.Now().Add(time.Minute)
	a.call("GET", "/me", sign(jwt.SigningMethodHS256, jwtKey, soon), "", 200, nil)
	a.call("GET", "/me", "", "", 401, nil)
	a.call("GET", "/me", sign(jwt.SigningMethodHS256, jwtKey, time.Now().Add(-time.Minute)), "", 401, nil)
	a.call("GET", "/me", sign(jwt.SigningMethodHS256, []byte("a-different-key-of-32-characters!!!!"), soon), "", 401, nil)
	a.call("GET", "/me", sign(jwt.SigningMethodNone, jwt.UnsafeAllowNoneSignatureType, soon), "", 401, nil)
}

func TestRefreshRotatesAndReuseEndsSession(t *testing.T) {
	a := newAPI(t, nil)
	one := a.signIn(t.Name())
	elsewhere := a.signIn(t.Name())
	two := a.refresh(one.Refresh, 200)
	a.call("GET", "/me", two.Access, "", 200, nil)

	a.refresh(one.Refresh, 401) // Reused.
	a.refresh(two.Refresh, 401) // So the newest token died too.
	a.refresh(elsewhere.Refresh, 200)
	a.refresh("made-up", 401)
}

func TestSimultaneousRefreshHasOneWinner(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name())
	codes := make(chan int, 5)
	for range cap(codes) {
		go func() {
			w := httptest.NewRecorder()
			a.h.ServeHTTP(w, httptest.NewRequest("POST", "/api/v1/auth/refresh",
				strings.NewReader(`{"refresh_token":"`+s.Refresh+`"}`)))
			codes <- w.Code
		}()
	}
	wins := 0
	for range cap(codes) {
		if <-codes == 200 {
			wins++
		}
	}
	if wins != 1 {
		t.Errorf("%d refreshes succeeded, want 1", wins)
	}
}

func TestExpiredRefresh(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name())
	if _, err := db.Exec(t.Context(), `UPDATE refresh_tokens SET expires_at = now() - interval '1 second' WHERE user_id = $1`, s.User.ID); err != nil {
		t.Fatal(err)
	}
	a.refresh(s.Refresh, 401)
}

func TestLogoutEndsSession(t *testing.T) {
	a := newAPI(t, nil)
	one := a.signIn(t.Name())
	two := a.refresh(one.Refresh, 200)
	// The app may send the token that was just replaced.
	a.call("POST", "/auth/logout", two.Access, `{"refresh_token":"`+one.Refresh+`"}`, 200, nil)
	a.refresh(two.Refresh, 401)
}

func TestLogoutCannotEndSomeoneElsesSession(t *testing.T) {
	a := newAPI(t, nil)
	mine, theirs := a.signIn(t.Name()+"-a"), a.signIn(t.Name()+"-b")
	a.call("POST", "/auth/logout", mine.Access, `{"refresh_token":"`+theirs.Refresh+`"}`, 200, nil)
	a.refresh(theirs.Refresh, 200)
}

func TestRoles(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name())
	a.call("PUT", "/admin/anything", "", "", 401, nil)
	a.call("PUT", "/admin/anything", s.Access, "", 403, nil)
	a.call("PATCH", "/me/settings", s.Access, `{"role":"admin"}`, 400, nil)
	if _, err := db.Exec(t.Context(), `UPDATE users SET role = 'admin' WHERE id = $1`, s.User.ID); err != nil {
		t.Fatal(err)
	}
	admin := a.refresh(s.Refresh, 200)
	a.call("PUT", "/admin/anything", admin.Access, "", 404, nil)
}

func TestRateLimits(t *testing.T) {
	a := newAPI(t, func(o *server.Options) { o.AuthPerIP, o.PerUser = 3, 2 })
	s, other := a.signIn(t.Name()+"-a"), a.signIn(t.Name()+"-b")
	a.refresh("x", 401)
	a.refresh("x", 429)
	a.call("GET", "/me", s.Access, "", 200, nil)
	a.call("GET", "/me", s.Access, "", 200, nil)
	a.call("GET", "/me", s.Access, "", 429, nil)
	a.call("GET", "/me", other.Access, "", 200, nil)
}

func TestSettingsStayPrivateAndPartial(t *testing.T) {
	a := newAPI(t, nil)
	mine, theirs := a.signIn(t.Name()+"-a"), a.signIn(t.Name()+"-b")
	type me struct {
		ID         string
		HasBike    bool   `json:"has_bike"`
		QuietStart string `json:"quiet_start"`
		QuietEnd   string `json:"quiet_end"`
		Nudges     map[string]bool
	}
	var m, other me
	a.call("PATCH", "/me/settings", mine.Access, `{"has_bike":true,"quiet_start":"23:30","nudges":{"dining":false}}`, 200, nil)
	a.call("GET", "/me", mine.Access, "", 200, &m)
	if !m.HasBike || m.QuietStart != "23:30" || m.QuietEnd != "07:00" || m.Nudges["dining"] || !m.Nudges["travel"] || len(m.Nudges) != 5 {
		t.Errorf("settings not saved as sent: %+v", m)
	}
	a.call("GET", "/me", theirs.Access, "", 200, &other)
	if other.ID == m.ID || other.HasBike || !other.Nudges["dining"] {
		t.Errorf("another student's settings changed: %+v", other)
	}
	a.call("PATCH", "/me/settings", mine.Access, `{"quiet_end":"7am"}`, 400, nil)
	a.call("PATCH", "/me/settings", mine.Access, `{`, 400, nil)
}

func TestInterests(t *testing.T) {
	a := newAPI(t, nil)
	mine, theirs := a.signIn(t.Name()+"-a"), a.signIn(t.Name()+"-b")
	check := func(access, want string) {
		t.Helper()
		var got []string
		a.call("GET", "/me/interests", access, "", 200, &got)
		if got == nil || strings.Join(got, ",") != want {
			t.Errorf("got %v, want %q", got, want)
		}
	}
	a.call("PUT", "/me/interests", mine.Access, `{"interests":["Tech","Art","Art"]}`, 200, nil)
	check(mine.Access, "Art,Tech")
	check(theirs.Access, "")
	a.call("PUT", "/me/interests", mine.Access, `{"interests":["Nope"]}`, 400, nil)
	check(mine.Access, "Art,Tech")
	a.call("PUT", "/me/interests", mine.Access, `{"interests":[]}`, 200, nil)
	check(mine.Access, "")
}

func TestDeleteAccountRemovesEverything(t *testing.T) {
	a := newAPI(t, nil)
	s := a.signIn(t.Name())
	a.call("PUT", "/me/interests", s.Access, `{"interests":["Art"]}`, 200, nil)
	a.call("DELETE", "/me", s.Access, "", 200, nil)
	var left int
	err := db.QueryRow(t.Context(), `SELECT (SELECT count(*) FROM users WHERE id = $1)
		+ (SELECT count(*) FROM refresh_tokens WHERE user_id = $1)
		+ (SELECT count(*) FROM user_interests WHERE user_id = $1)`, s.User.ID).Scan(&left)
	if err != nil || left != 0 {
		t.Errorf("%d rows left, err %v", left, err)
	}
	a.refresh(s.Refresh, 401)
	a.call("GET", "/me", s.Access, "", 401, nil)
	a.call("PUT", "/me/interests", s.Access, `{"interests":["Art"]}`, 401, nil)
}

func TestDevLoginIsOffByDefault(t *testing.T) {
	newAPI(t, nil).call("POST", "/auth/dev", "", "{}", 404, nil)
	newAPI(t, func(o *server.Options) { o.DevLogin = true }).call("POST", "/auth/dev", "", "{}", 200, nil)
}

func TestSeedHasNoDuplicates(t *testing.T) {
	var b, h, i int
	err := db.QueryRow(t.Context(), `SELECT (SELECT count(*) FROM buildings),
		(SELECT count(*) FROM dining_halls), (SELECT count(*) FROM interests)`).Scan(&b, &h, &i)
	if err != nil || b != 7 || h != 4 || i != 7 {
		t.Errorf("got %d buildings, %d halls, %d interests, err %v", b, h, i, err)
	}
}
