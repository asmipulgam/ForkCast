package config

import "testing"

func TestUnsafeSettingsAreRefused(t *testing.T) {
	good := map[string]string{
		"APP_ENV": "production", "DATABASE_URL": "x", "REDIS_ADDR": "x", "GOOGLE_CLIENT_ID": "x",
		"JWT_SIGNING_KEY": "0123456789abcdef0123456789abcdef", "DEV_LOGIN": "", "CORS_ORIGIN": "",
		"CANVAS_FEED_KEY": "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=",
	}
	for name, tc := range map[string]struct {
		key, value string
		ok         bool
	}{
		"good production":            {"APP_ENV", "production", true},
		"dev login in production":    {"DEV_LOGIN", "true", false},
		"CORS in production":         {"CORS_ORIGIN", "http://localhost:5173", false},
		"no client ID in production": {"GOOGLE_CLIENT_ID", "", false},
		"short key":                  {"JWT_SIGNING_KEY", "short", false},
		"no Canvas key":              {"CANVAS_FEED_KEY", "", false},
		"short Canvas key":           {"CANVAS_FEED_KEY", "c2hvcnQ=", false},
	} {
		t.Run(name, func(t *testing.T) {
			for k, v := range good {
				t.Setenv(k, v)
			}
			t.Setenv(tc.key, tc.value)
			if _, err := Load(); (err == nil) != tc.ok {
				t.Errorf("err = %v", err)
			}
		})
	}
	// A missing APP_ENV must count as production.
	for k, v := range good {
		t.Setenv(k, v)
	}
	t.Setenv("APP_ENV", "")
	t.Setenv("DEV_LOGIN", "true")
	if _, err := Load(); err == nil {
		t.Error("dev login allowed without APP_ENV")
	}
}
