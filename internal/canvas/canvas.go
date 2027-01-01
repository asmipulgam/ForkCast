// Package canvas checks and encrypts Canvas calendar feed links. Anyone who has
// a link can read that student's due dates, so treat it like a password.
package canvas

import (
	"crypto/aes"
	"crypto/cipher"
	"net/url"
	"regexp"
	"strings"
)

// The server will download these links, so it only accepts ASU's own Canvas.
// Otherwise someone could point it at a private address.
var (
	hosts    = map[string]bool{"canvas.asu.edu": true, "asu.instructure.com": true}
	feedPath = regexp.MustCompile(`^/feeds/calendars/[A-Za-z0-9_-]{1,200}\.ics$`)
)

// CleanFeed returns the link in its standard form, or false when it isn't an
// ASU Canvas calendar feed.
func CleanFeed(raw string) (string, bool) {
	u, err := url.Parse(strings.TrimSpace(raw))
	if err != nil || u.Scheme != "https" || u.User != nil {
		return "", false
	}
	host := strings.ToLower(u.Host) // Includes the port, so any port is refused.
	if !hosts[host] || !feedPath.MatchString(u.EscapedPath()) || u.RawQuery != "" {
		return "", false
	}
	return "https://" + host + u.Path, true
}

// Box locks and unlocks feed links with AES-256-GCM.
type Box struct{ aead cipher.AEAD }

// NewBox needs a 32-byte key.
func NewBox(key []byte) (*Box, error) {
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	aead, err := cipher.NewGCMWithRandomNonce(block)
	if err != nil {
		return nil, err
	}
	return &Box{aead}, nil
}

// Seal encrypts a link. The user ID is mixed in, so a value copied onto another
// student's row won't open.
func (b *Box) Seal(userID, feed string) []byte {
	return b.aead.Seal(nil, nil, []byte(feed), []byte(userID))
}

// Open decrypts what Seal made for the same user.
func (b *Box) Open(userID string, sealed []byte) (string, error) {
	feed, err := b.aead.Open(nil, nil, sealed, []byte(userID))
	return string(feed), err
}
