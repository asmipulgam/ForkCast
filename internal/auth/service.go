// Package auth handles sign-in, sessions, roles and rate limits.
package auth

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/asmipulgam/ForkCast/internal/httpx"
	"github.com/asmipulgam/ForkCast/internal/store"
)

type Service struct {
	DB     *pgxpool.Pool
	Google *GoogleVerifier
	JWTKey []byte
}

type tokenResponse struct {
	AccessToken  string    `json:"access_token"`
	RefreshToken string    `json:"refresh_token"`
	User         tokenUser `json:"user"`
}

type tokenUser struct {
	ID   string `json:"id"`
	Role string `json:"role"`
}

// SignInGoogle is POST /auth/google.
func (s *Service) SignInGoogle(w http.ResponseWriter, r *http.Request) {
	var in struct {
		IDToken string `json:"id_token"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	g, err := s.Google.Verify(r.Context(), in.IDToken)
	if err != nil {
		slog.WarnContext(r.Context(), "google token rejected", "err", err)
		httpx.Error(w, http.StatusUnauthorized, "invalid_google_token", "Google didn't confirm who you are. Try again.")
		return
	}
	s.signIn(w, r, g)
}

// SignInDev is POST /auth/dev. The router only adds it when DEV_LOGIN is on.
func (s *Service) SignInDev(w http.ResponseWriter, r *http.Request) {
	s.signIn(w, r, GoogleUser{Sub: "dev-user", Email: "dev@example.com", Name: "Dev Student"})
}

func (s *Service) signIn(w http.ResponseWriter, r *http.Request, g GoogleUser) {
	q := store.New(s.DB)
	u, err := q.UpsertGoogleUser(r.Context(), store.UpsertGoogleUserParams{
		GoogleSub: g.Sub, Email: g.Email, Name: g.Name,
	})
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	s.respond(w, r, func() (tokenResponse, error) {
		return s.issue(r.Context(), q, u, uuid.NewString())
	})
}

// issue creates an access token plus the next refresh token of a session.
func (s *Service) issue(ctx context.Context, q *store.Queries, u store.User, sessionID string) (tokenResponse, error) {
	now := time.Now()
	access, err := signAccess(s.JWTKey, u.ID, u.Role, now)
	if err != nil {
		return tokenResponse{}, err
	}
	refresh, hash := newRefresh()
	err = q.CreateRefreshToken(ctx, store.CreateRefreshTokenParams{
		UserID: u.ID, SessionID: sessionID, TokenHash: hash, ExpiresAt: now.Add(refreshTTL),
	})
	return tokenResponse{access, refresh, tokenUser{u.ID, u.Role}}, err
}

var errBadRefresh = errors.New("refresh token rejected")

// Refresh is POST /auth/refresh.
func (s *Service) Refresh(w http.ResponseWriter, r *http.Request) {
	var in struct {
		RefreshToken string `json:"refresh_token"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	s.respond(w, r, func() (tokenResponse, error) { return s.rotate(r.Context(), in.RefreshToken) })
}

func (s *Service) rotate(ctx context.Context, token string) (tokenResponse, error) {
	tx, err := s.DB.Begin(ctx)
	if err != nil {
		return tokenResponse{}, err
	}
	defer tx.Rollback(ctx) // Does nothing after a commit.
	q := store.New(tx)

	t, err := q.LockRefreshToken(ctx, hashToken(token))
	if errors.Is(err, pgx.ErrNoRows) {
		return tokenResponse{}, errBadRefresh
	}
	if err != nil {
		return tokenResponse{}, err
	}
	if t.RevokedAt != nil || time.Now().After(t.ExpiresAt) {
		return tokenResponse{}, errBadRefresh
	}
	if t.UsedAt != nil {
		// Someone has a copy of an old token. We can't tell who is genuine, so
		// end the session for both.
		if err := q.RevokeSession(ctx, t.SessionID); err != nil {
			return tokenResponse{}, err
		}
		if err := tx.Commit(ctx); err != nil {
			return tokenResponse{}, err
		}
		slog.WarnContext(ctx, "refresh token reused, session revoked", "user", t.UserID)
		return tokenResponse{}, errBadRefresh
	}
	if err := q.MarkRefreshTokenUsed(ctx, t.ID); err != nil {
		return tokenResponse{}, err
	}
	// Reading the user again picks up a changed role.
	u, err := q.GetUser(ctx, t.UserID)
	if err != nil {
		return tokenResponse{}, err
	}
	out, err := s.issue(ctx, q, u, t.SessionID)
	if err != nil {
		return tokenResponse{}, err
	}
	return out, tx.Commit(ctx)
}

func (s *Service) respond(w http.ResponseWriter, r *http.Request, f func() (tokenResponse, error)) {
	out, err := f()
	switch {
	case errors.Is(err, errBadRefresh):
		httpx.Unauthorized(w)
	case err != nil:
		httpx.Internal(w, r, err)
	default:
		w.Header().Set("Cache-Control", "no-store")
		httpx.JSON(w, http.StatusOK, out)
	}
}

// Logout is POST /auth/logout. It ends the whole session, even when the app
// sends a refresh token that was replaced a moment ago.
func (s *Service) Logout(w http.ResponseWriter, r *http.Request) {
	var in struct {
		RefreshToken string `json:"refresh_token"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	err := store.New(s.DB).RevokeSessionByToken(r.Context(), store.RevokeSessionByTokenParams{
		TokenHash: hashToken(in.RefreshToken), UserID: UserID(r),
	})
	if err != nil {
		httpx.Internal(w, r, err)
		return
	}
	httpx.JSON(w, http.StatusOK, struct{}{})
}
