package middleware

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/heisenberg-os/backend/internal/auth"
	"github.com/heisenberg-os/backend/internal/config"
	"github.com/heisenberg-os/backend/pkg/response"
)

// JWTAuth requires a valid token, taken from "Authorization: Bearer ..." (mobile, scripts)
// or from the httpOnly session cookie (browser). The caller's id is stored in the context
// as auth.UserIDKey. check (auth.CheckSession) decides whether the session behind a correctly
// signed token still stands; it is a parameter so this package can be tested without a database.
func JWTAuth(cfg *config.Config, check func(ctx context.Context, userID uint, version int) error) gin.HandlerFunc {
	secret := []byte(cfg.JWTSecret)
	return func(c *gin.Context) {
		token := tokenFromRequest(c)
		if token == "" {
			response.Fail(c, http.StatusUnauthorized, "authentication required")
			c.Abort()
			return
		}
		claims, err := auth.ParseToken(secret, token)
		if err != nil {
			response.Fail(c, http.StatusUnauthorized, "invalid or expired token")
			c.Abort()
			return
		}
		if err := check(c.Request.Context(), claims.UserID, claims.Version); err != nil {
			switch {
			case errors.Is(err, auth.ErrUserNotFound):
				response.Fail(c, http.StatusUnauthorized, "this account no longer exists")
			case errors.Is(err, auth.ErrSessionRevoked):
				response.Fail(c, http.StatusUnauthorized, "this session has ended - sign in again")
			default:
				slog.ErrorContext(c.Request.Context(), "session check failed", "error", err)
				response.Fail(c, http.StatusServiceUnavailable, "could not check your session")
			}
			c.Abort()
			return
		}
		c.Set(auth.UserIDKey, claims.UserID)
		c.Next()
	}
}

func tokenFromRequest(c *gin.Context) string {
	if header := c.GetHeader("Authorization"); header != "" {
		if len(header) > 7 && strings.EqualFold(header[:7], "bearer ") {
			return strings.TrimSpace(header[7:])
		}
		return ""
	}
	if cookie, err := c.Cookie(auth.CookieName); err == nil {
		return cookie
	}
	return ""
}
