// Package server wires every route together.
package server

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/go-chi/cors"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/redis/go-redis/v9"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/canvas"
	"github.com/asmipulgam/ForkCast/internal/deadlines"
	"github.com/asmipulgam/ForkCast/internal/dining"
	"github.com/asmipulgam/ForkCast/internal/httpx"
	"github.com/asmipulgam/ForkCast/internal/profile"
	"github.com/asmipulgam/ForkCast/internal/schedule"
)

type Options struct {
	DB     *pgxpool.Pool
	Redis  *redis.Client
	Google *auth.GoogleVerifier
	JWTKey []byte
	Canvas *canvas.Syncer

	DevLogin   bool
	CORSOrigin string

	// Requests a minute. A campus network can put many students behind one IP
	// address, so AuthPerIP must not be tiny.
	AuthPerIP, PerUser int64
}

func New(o Options) http.Handler {
	a := &auth.Service{DB: o.DB, Google: o.Google, JWTKey: o.JWTKey}
	p := profile.Handler{DB: o.DB, Canvas: o.Canvas}
	c := schedule.Handler{DB: o.DB}
	d := deadlines.Handler{DB: o.DB}
	f := dining.Handler{DB: o.DB, Redis: o.Redis}
	r := chi.NewRouter()
	r.Use(logRequests, middleware.Recoverer)
	if o.CORSOrigin != "" {
		r.Use(cors.Handler(cors.Options{
			AllowedOrigins: []string{o.CORSOrigin},
			AllowedMethods: []string{"GET", "POST", "PUT", "PATCH", "DELETE"},
			AllowedHeaders: []string{"Authorization", "Content-Type"},
		}))
	}
	r.NotFound(notFound)
	r.MethodNotAllowed(func(w http.ResponseWriter, _ *http.Request) {
		httpx.Error(w, http.StatusMethodNotAllowed, "method_not_allowed", "That isn't available.")
	})
	r.Get("/healthz", health(o.DB, o.Redis))

	r.Route("/api/v1", func(r chi.Router) {
		// No access token needed.
		r.Group(func(r chi.Router) {
			r.Use(auth.RateLimit(o.Redis, "auth", o.AuthPerIP, auth.ByIP))
			r.Post("/auth/google", a.SignInGoogle)
			r.Post("/auth/refresh", a.Refresh)
			if o.DevLogin {
				r.Post("/auth/dev", a.SignInDev)
			}
		})
		// Signed-in students.
		r.Group(func(r chi.Router) {
			r.Use(a.RequireUser, auth.RateLimit(o.Redis, "user", o.PerUser, auth.UserID))
			r.Post("/auth/logout", a.Logout)
			r.Get("/me", p.Get)
			r.Delete("/me", p.Delete)
			r.Patch("/me/settings", p.Update)
			r.Get("/me/interests", p.GetInterests)
			r.Put("/me/interests", p.PutInterests)
			r.Put("/me/canvas-feed", p.PutCanvasFeed)
			r.Delete("/me/canvas-feed", p.DeleteCanvasFeed)
			r.Get("/buildings", c.Buildings)
			r.Get("/classes", c.List)
			r.Post("/classes", c.Create)
			r.Delete("/classes/{id}", c.Delete)
			r.Post("/classes/{id}/skip", c.Skip)
			r.Get("/activities", c.Activities)
			r.Get("/deadlines", d.List)
			r.Patch("/deadlines/{id}", d.Update)
			r.Get("/dining/halls", f.Halls)
			r.Get("/dining/favorite", f.Favorite)
			// The app sends one every 5 minutes.
			r.With(auth.RateLimit(o.Redis, "ping", 4, auth.UserID)).Post("/location/ping", f.Ping)
			r.Route("/admin", func(r chi.Router) {
				r.Use(auth.RequireAdmin)
				r.Put("/dining/{id}/hours", f.Correct)
				// Without this, students would get 404 instead of 403.
				r.HandleFunc("/*", notFound)
			})
		})
	})
	return r
}

func notFound(w http.ResponseWriter, _ *http.Request) {
	httpx.Error(w, http.StatusNotFound, "not_found", "I couldn't find that.")
}

func health(db *pgxpool.Pool, rdb *redis.Client) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
		defer cancel()
		out, status := map[string]string{"postgres": "ok", "redis": "ok"}, http.StatusOK
		if db.Ping(ctx) != nil {
			out["postgres"], status = "down", http.StatusServiceUnavailable
		}
		if rdb.Ping(ctx).Err() != nil {
			out["redis"], status = "down", http.StatusServiceUnavailable
		}
		httpx.JSON(w, status, out)
	}
}

// logRequests never logs headers or bodies, because they carry tokens.
func logRequests(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		ww := middleware.NewWrapResponseWriter(w, r.ProtoMajor)
		next.ServeHTTP(ww, r)
		slog.Info("request", "method", r.Method, "path", r.URL.Path,
			"status", ww.Status(), "ms", time.Since(start).Milliseconds())
	})
}
