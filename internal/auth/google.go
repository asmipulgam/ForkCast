package auth

import (
	"context"
	"errors"
	"fmt"

	"google.golang.org/api/idtoken"
)

type GoogleUser struct{ Sub, Email, Name string }

// GoogleVerifier checks ID tokens against Google's public keys.
type GoogleVerifier struct {
	validator *idtoken.Validator
	clientID  string
}

func NewGoogleVerifier(ctx context.Context, clientID string, opts ...idtoken.ClientOption) (*GoogleVerifier, error) {
	v, err := idtoken.NewValidator(ctx, opts...)
	return &GoogleVerifier{validator: v, clientID: clientID}, err
}

func (g *GoogleVerifier) Verify(ctx context.Context, token string) (GoogleUser, error) {
	// An empty client ID would make Validate skip the audience check.
	if g.clientID == "" {
		return GoogleUser{}, errors.New("GOOGLE_CLIENT_ID is not set")
	}
	// Validate checks the signature, the audience and the expiry.
	p, err := g.validator.Validate(ctx, token, g.clientID)
	if err != nil {
		return GoogleUser{}, err
	}
	// It does not check the issuer, so do that here.
	if p.Issuer != "https://accounts.google.com" && p.Issuer != "accounts.google.com" {
		return GoogleUser{}, fmt.Errorf("unexpected issuer %q", p.Issuer)
	}
	if p.Subject == "" {
		return GoogleUser{}, errors.New("token has no subject")
	}
	email, _ := p.Claims["email"].(string)
	name, _ := p.Claims["name"].(string)
	return GoogleUser{Sub: p.Subject, Email: email, Name: name}, nil
}
