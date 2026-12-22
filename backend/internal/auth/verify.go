package auth

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/models"
	"gorm.io/gorm"
)

// VerifyTTL is how long an emailed verification link works.
const VerifyTTL = 48 * time.Hour

var ErrVerifyInvalid = errors.New("this verification link is invalid or expired - ask for a new one")

// What a signed action token is good for. Each purpose has its own issuer, so a token never works
// as a session or for another purpose.
const (
	purposeVerifyEmail = Issuer + "/verify-email"
	purposeTwoFactor   = Issuer + "/two-factor"
)

type actionClaims struct {
	UserID  uint   `json:"user_id"`
	Version int    `json:"ver,omitempty"`
	Email   string `json:"email,omitempty"`
	jwt.RegisteredClaims
}

func issueAction(secret []byte, purpose string, claims actionClaims, ttl time.Duration, now time.Time) (string, error) {
	claims.RegisteredClaims = jwt.RegisteredClaims{
		Issuer:    purpose,
		Subject:   fmt.Sprint(claims.UserID),
		IssuedAt:  jwt.NewNumericDate(now),
		ExpiresAt: jwt.NewNumericDate(now.Add(ttl)),
	}
	return jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString(secret)
}

func parseAction(secret []byte, purpose, token string, now time.Time) (*actionClaims, error) {
	claims := &actionClaims{}
	_, err := jwt.ParseWithClaims(token, claims,
		func(*jwt.Token) (any, error) { return secret, nil },
		jwt.WithValidMethods([]string{jwt.SigningMethodHS256.Alg()}),
		jwt.WithIssuer(purpose),
		jwt.WithExpirationRequired(),
		jwt.WithTimeFunc(func() time.Time { return now }),
	)
	if err != nil {
		return nil, err
	}
	if claims.UserID == 0 {
		return nil, errors.New("invalid token")
	}
	return claims, nil
}

// VerifyEmail confirms the address a link was sent to. Opening the link again is fine.
func VerifyEmail(ctx context.Context, secret []byte, token string, now time.Time) error {
	claims, err := parseAction(secret, purposeVerifyEmail, token, now)
	if err != nil || claims.Email == "" {
		return ErrVerifyInvalid
	}
	res := db.DB.WithContext(ctx).Model(&models.User{}).
		Where("id = ? AND email = ?", claims.UserID, claims.Email).
		Update("email_verified_at", gorm.Expr("COALESCE(email_verified_at, ?)", now))
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return ErrVerifyInvalid
	}
	return nil
}
