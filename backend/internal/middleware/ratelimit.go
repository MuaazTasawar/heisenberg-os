package middleware

import (
	"fmt"
	"math"
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/heisenberg-os/backend/internal/ratelimit"
	"github.com/heisenberg-os/backend/pkg/response"
)

// RateLimit returns middleware allowing limit requests per client IP per window, and answering 429
// beyond that. Copies of the API share the counts of the same name. A limit of 0 or less disables it.
func RateLimit(name string, limit int, per time.Duration) gin.HandlerFunc {
	if limit <= 0 {
		return func(c *gin.Context) { c.Next() }
	}
	limiter := ratelimit.New(name, limit, per)
	return func(c *gin.Context) {
		d := limiter.Allow(c.Request.Context(), c.ClientIP())
		c.Header("X-RateLimit-Limit", strconv.Itoa(limit))
		c.Header("X-RateLimit-Remaining", strconv.Itoa(d.Remaining))
		if !d.Allowed {
			seconds := max(1, int(math.Ceil(d.RetryAfter.Seconds())))
			c.Header("Retry-After", strconv.Itoa(seconds))
			response.Fail(c, http.StatusTooManyRequests,
				fmt.Sprintf("too many requests - try again in %d seconds", seconds))
			c.Abort()
			return
		}
		c.Next()
	}
}
