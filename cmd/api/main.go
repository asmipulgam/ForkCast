// Command api runs the ForkCast API.
package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/redis/go-redis/v9"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/canvas"
	"github.com/asmipulgam/ForkCast/internal/config"
	"github.com/asmipulgam/ForkCast/internal/dining"
	"github.com/asmipulgam/ForkCast/internal/server"
)

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	if err := run(); err != nil {
		slog.Error("stopped", "err", err)
		os.Exit(1)
	}
}

func run() error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	cfg, err := config.Load()
	if err != nil {
		return err
	}
	db, err := pgxpool.New(ctx, cfg.DatabaseURL)
	if err != nil {
		return err
	}
	defer db.Close()
	rdb := redis.NewClient(&redis.Options{Addr: cfg.RedisAddr})
	defer rdb.Close()
	google, err := auth.NewGoogleVerifier(ctx, cfg.GoogleClientID)
	if err != nil {
		return err
	}
	box, err := canvas.NewBox(cfg.CanvasKey)
	if err != nil {
		return err
	}
	feeds := &canvas.Syncer{DB: db, Box: box, Client: canvas.NewClient()}
	go feeds.Run(ctx)
	go dining.Checker{DB: db, Client: http.DefaultClient}.Run(ctx)
	srv := &http.Server{
		Addr: cfg.Addr,
		Handler: server.New(server.Options{
			DB: db, Redis: rdb, Google: google, JWTKey: cfg.JWTKey, Canvas: feeds,
			DevLogin: cfg.DevLogin, CORSOrigin: cfg.CORSOrigin,
			AuthPerIP: 60, PerUser: 120,
		}),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      30 * time.Second,
		IdleTimeout:       2 * time.Minute,
	}
	go func() {
		<-ctx.Done()
		slog.Info("shutting down")
		c, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		_ = srv.Shutdown(c)
	}()
	slog.Info("listening", "addr", cfg.Addr, "dev", cfg.Dev, "dev_login", cfg.DevLogin)
	if err := srv.ListenAndServe(); !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}
