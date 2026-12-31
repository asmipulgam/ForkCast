package auth

import (
	"context"
	"log/slog"
	"net"
	"net/http"
	"strings"
	"time"

	"github.com/redis/go-redis/v9"

	"github.com/asmipulgam/ForkCast/internal/httpx"
)

type ctxKey struct{}

// RequireUser lets a request through only with a valid access token.
func (s *Service) RequireUser(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
		if !ok {
			httpx.Unauthorized(w)
			return
		}
		c, err := parseAccess(s.JWTKey, token)
		if err != nil {
			httpx.Unauthorized(w)
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), ctxKey{}, c)))
	})
}

// UserID is the signed-in user. Handlers must use this and never an ID from
// the URL or the body.
func UserID(r *http.Request) string { return r.Context().Value(ctxKey{}).(*claims).Subject }

// RequireAdmin goes after RequireUser.
func RequireAdmin(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Context().Value(ctxKey{}).(*claims).Role != "admin" {
			httpx.Error(w, http.StatusForbidden, "forbidden", "Only admins can do that.")
			return
		}
		next.ServeHTTP(w, r)
	})
}

// ByIP keys a rate limit on the caller's address.
func ByIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

// RateLimit allows limit requests a minute for each key.
func RateLimit(rdb *redis.Client, name string, limit int64, key func(*http.Request) string) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			k := "rate:" + name + ":" + key(r)
			pipe := rdb.TxPipeline()
			count := pipe.Incr(r.Context(), k)
			pipe.ExpireNX(r.Context(), k, time.Minute)
			if _, err := pipe.Exec(r.Context()); err != nil {
				// A Redis outage shouldn't lock every student out.
				slog.ErrorContext(r.Context(), "rate limit skipped", "err", err)
			} else if count.Val() > limit {
				w.Header().Set("Retry-After", "60")
				httpx.Error(w, http.StatusTooManyRequests, "rate_limited", "That's a lot of requests. Wait a minute and try again.")
				return
			}
			next.ServeHTTP(w, r)
		})
	}
}
