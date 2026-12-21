package middleware

import (
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"regexp"
	"runtime/debug"
	"slices"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/heisenberg-os/backend/internal/auth"
	"github.com/heisenberg-os/backend/internal/logging"
	"github.com/heisenberg-os/backend/pkg/response"
)

// RequestIDHeader carries the id of a request, in both directions.
const RequestIDHeader = "X-Request-ID"

// Only a harmless id from a proxy is reused: it ends up in logs and in a response header.
var requestIDPattern = regexp.MustCompile(`^[A-Za-z0-9._-]{1,64}$`)

// RequestID gives every request an id: the one a proxy sent, or a new random one. It is
// returned in the response and added to every log line of the request.
func RequestID() gin.HandlerFunc {
	return func(c *gin.Context) {
		id := c.GetHeader(RequestIDHeader)
		if !requestIDPattern.MatchString(id) {
			id = newRequestID()
		}
		c.Header(RequestIDHeader, id)
		c.Request = c.Request.WithContext(logging.WithRequestID(c.Request.Context(), id))
		c.Next()
	}
}

func newRequestID() string {
	var b [12]byte
	_, _ = rand.Read(b[:]) // never fails since Go 1.24
	return hex.EncodeToString(b[:])
}

// AccessLog writes one line per request, except for the paths in skip. The query string is left
// out on purpose: it can contain things that do not belong in a log.
func AccessLog(skip ...string) gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		path := c.Request.URL.Path
		c.Next()
		if slices.Contains(skip, path) {
			return
		}
		status := c.Writer.Status()
		level := slog.LevelInfo
		if status >= http.StatusInternalServerError {
			level = slog.LevelError
		}
		attrs := []slog.Attr{
			slog.String("method", c.Request.Method),
			slog.String("path", path),
			slog.Int("status", status),
			slog.Float64("duration_ms", float64(time.Since(start).Microseconds())/1000),
			slog.Int("bytes", max(c.Writer.Size(), 0)),
			slog.String("client_ip", c.ClientIP()),
		}
		if id := c.GetUint(auth.UserIDKey); id != 0 {
			attrs = append(attrs, slog.Uint64("user_id", uint64(id)))
		}
		slog.LogAttrs(c.Request.Context(), level, "request", attrs...)
	}
}

// Recover turns a panic into a logged error and an ordinary 500 answer.
func Recover() gin.HandlerFunc {
	return gin.CustomRecoveryWithWriter(io.Discard, func(c *gin.Context, err any) {
		slog.ErrorContext(c.Request.Context(), "panic", "error", fmt.Sprint(err), "stack", string(debug.Stack()))
		if !c.Writer.Written() {
			response.Fail(c, http.StatusInternalServerError, "something went wrong")
		}
		c.Abort()
	})
}
