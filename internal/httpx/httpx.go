// Package httpx holds the JSON helpers every handler shares.
package httpx

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
)

func JSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

// Error writes the one error shape the API uses. The app shows message to the
// student, so write it for them.
func Error(w http.ResponseWriter, status int, code, message string) {
	JSON(w, status, map[string]string{"error": code, "message": message})
}

// Internal logs the real error and tells the client nothing about it.
func Internal(w http.ResponseWriter, r *http.Request, err error) {
	slog.ErrorContext(r.Context(), "request failed", "method", r.Method, "path", r.URL.Path, "err", err)
	Error(w, http.StatusInternalServerError, "internal", "Something went wrong. Try again in a bit.")
}

func Unauthorized(w http.ResponseWriter) {
	Error(w, http.StatusUnauthorized, "invalid_token", "Please sign in again.")
}

// Decode reads a JSON body into v. It answers 400 itself and returns false when
// the body is too big, malformed, or has fields v doesn't know.
func Decode(w http.ResponseWriter, r *http.Request, v any) bool {
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64<<10))
	d.DisallowUnknownFields()
	err := d.Decode(v)
	if err == nil && d.Decode(&struct{}{}) == io.EOF {
		return true
	}
	Error(w, http.StatusBadRequest, "bad_request", "That request didn't look right.")
	return false
}
