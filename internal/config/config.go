// Package config reads settings from environment variables and refuses unsafe ones.
package config

import (
	"encoding/base64"
	"errors"
	"os"
)

type Config struct {
	Dev            bool
	Addr           string
	DatabaseURL    string
	RedisAddr      string
	JWTKey         []byte
	CanvasKey      []byte
	GoogleClientID string
	DevLogin       bool
	CORSOrigin     string
}

func Load() (Config, error) {
	c := Config{
		Dev:            os.Getenv("APP_ENV") == "development",
		Addr:           os.Getenv("ADDR"),
		DatabaseURL:    os.Getenv("DATABASE_URL"),
		RedisAddr:      os.Getenv("REDIS_ADDR"),
		JWTKey:         []byte(os.Getenv("JWT_SIGNING_KEY")),
		GoogleClientID: os.Getenv("GOOGLE_CLIENT_ID"),
		DevLogin:       os.Getenv("DEV_LOGIN") == "true",
		CORSOrigin:     os.Getenv("CORS_ORIGIN"),
	}
	// A bad value leaves the wrong length, which is refused below.
	c.CanvasKey, _ = base64.StdEncoding.DecodeString(os.Getenv("CANVAS_FEED_KEY"))
	if c.Addr == "" {
		c.Addr = ":8080"
	}
	switch {
	case c.DatabaseURL == "":
		return c, errors.New("DATABASE_URL is not set")
	case c.RedisAddr == "":
		return c, errors.New("REDIS_ADDR is not set")
	case len(c.JWTKey) < 32:
		return c, errors.New("JWT_SIGNING_KEY must be at least 32 characters")
	case len(c.CanvasKey) != 32:
		return c, errors.New("CANVAS_FEED_KEY must be 32 random bytes in base64")
	case !c.Dev && c.DevLogin:
		return c, errors.New("DEV_LOGIN is only allowed when APP_ENV=development")
	case !c.Dev && c.CORSOrigin != "":
		return c, errors.New("CORS_ORIGIN is only allowed when APP_ENV=development")
	case !c.Dev && c.GoogleClientID == "":
		return c, errors.New("GOOGLE_CLIENT_ID is required in production")
	}
	return c, nil
}
