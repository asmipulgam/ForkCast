package auth

import (
	"crypto/rand"
	"crypto/sha256"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

const (
	accessTTL  = 15 * time.Minute
	refreshTTL = 30 * 24 * time.Hour
	issuer     = "forkcast"
)

type claims struct {
	Role string `json:"role"`
	jwt.RegisteredClaims
}

func signAccess(key []byte, userID, role string, now time.Time) (string, error) {
	return jwt.NewWithClaims(jwt.SigningMethodHS256, claims{
		Role: role,
		RegisteredClaims: jwt.RegisteredClaims{
			Issuer:    issuer,
			Subject:   userID,
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(now.Add(accessTTL)),
		},
	}).SignedString(key)
}

func parseAccess(key []byte, token string) (*claims, error) {
	c := &claims{}
	_, err := jwt.ParseWithClaims(token, c,
		func(*jwt.Token) (any, error) { return key, nil },
		jwt.WithValidMethods([]string{"HS256"}),
		jwt.WithIssuer(issuer),
		jwt.WithExpirationRequired())
	return c, err
}

// newRefresh returns a random token for the app and the hash we store.
func newRefresh() (token string, hash []byte) {
	token = rand.Text() + rand.Text()
	return token, hashToken(token)
}

// A plain SHA-256 is enough because the token is long and random; slow
// password hashes exist for guessable secrets.
func hashToken(token string) []byte {
	h := sha256.Sum256([]byte(token))
	return h[:]
}
