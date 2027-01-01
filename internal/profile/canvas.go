package profile

import (
	"errors"
	"net/http"

	"github.com/asmipulgam/ForkCast/internal/auth"
	"github.com/asmipulgam/ForkCast/internal/canvas"
	"github.com/asmipulgam/ForkCast/internal/httpx"
)

// PutCanvasFeed is PUT /me/canvas-feed. The link is never sent back or logged.
func (h Handler) PutCanvasFeed(w http.ResponseWriter, r *http.Request) {
	var in struct {
		FeedURL string `json:"feed_url"`
	}
	if !httpx.Decode(w, r, &in) {
		return
	}
	link, ok := canvas.CleanFeed(in.FeedURL)
	if !ok {
		httpx.Error(w, http.StatusBadRequest, "bad_feed", "That doesn't look like an ASU Canvas calendar feed link.")
		return
	}
	u, err := h.Canvas.Connect(r.Context(), auth.UserID(r), link)
	if errors.Is(err, canvas.ErrRefused) {
		httpx.Error(w, http.StatusBadRequest, "feed_refused", "Canvas didn't accept that link. Try copying it again.")
		return
	}
	respond(w, r, u, err)
}

// DeleteCanvasFeed is DELETE /me/canvas-feed. It also deletes the deadlines.
func (h Handler) DeleteCanvasFeed(w http.ResponseWriter, r *http.Request) {
	u, err := h.Canvas.Disconnect(r.Context(), auth.UserID(r))
	respond(w, r, u, err)
}
