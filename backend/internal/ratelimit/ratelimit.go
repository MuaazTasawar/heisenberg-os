// Package ratelimit counts requests in fixed windows. The counts live in Postgres, so any number of
// copies of the API enforce one limit together. When the database does not answer, each copy counts
// in its own memory until it does.
package ratelimit

import (
	"context"
	"log/slog"
	"time"

	"github.com/heisenberg-os/backend/internal/db"
)

// storeTimeout is generous on purpose: giving up means counting per copy, which is less strict, so
// a short burst that keeps the connection pool busy must not be enough to cause it.
const storeTimeout = 2 * time.Second

// Decision is the answer to one request.
type Decision struct {
	Allowed    bool
	Remaining  int           // requests left in this window
	RetryAfter time.Duration // when refused: how long until the window ends
}

// Limiter allows a number of requests per key and window.
type Limiter struct {
	name  string
	limit int
	per   time.Duration
	// refused remembers keys that are over the limit, so a flood costs no database work.
	refused *memory
	local   *memory
}

// New returns a limiter. name separates its counts from other limiters'; copies of the API share
// the counts of limiters with the same name.
func New(name string, limit int, per time.Duration) *Limiter {
	return &Limiter{name: name, limit: limit, per: per, refused: newMemory(limit, per), local: newMemory(limit, per)}
}

// Allow records one request for key and decides whether it may proceed. A limit of 0 or less
// allows everything.
func (l *Limiter) Allow(ctx context.Context, key string) Decision {
	if l.limit <= 0 {
		return Decision{Allowed: true}
	}
	if wait := l.refused.blocked(key); wait > 0 {
		return Decision{RetryAfter: wait}
	}
	if db.DB == nil {
		return l.local.allow(key)
	}
	count, wait, err := l.count(ctx, key)
	if err != nil {
		slog.WarnContext(ctx, "rate limit store failed, counting in memory", "limiter", l.name, "error", err)
		return l.local.allow(key)
	}
	if count > int64(l.limit) {
		l.refused.block(key, wait)
		return Decision{RetryAfter: wait}
	}
	return Decision{Allowed: true, Remaining: l.limit - int(count)}
}

// count adds one request to the shared counter. The database's clock decides when a window ends, so
// the servers' clocks do not have to agree.
func (l *Limiter) count(ctx context.Context, key string) (int64, time.Duration, error) {
	// A client that hangs up must not dodge being counted.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), storeTimeout)
	defer cancel()
	var row struct {
		Count   int64
		Seconds float64
	}
	err := db.DB.WithContext(ctx).Raw(`
		INSERT INTO rate_limits AS r (key, count, reset_at)
		VALUES (?, 1, now() + make_interval(secs => ?))
		ON CONFLICT (key) DO UPDATE SET
			count    = CASE WHEN r.reset_at <= now() THEN 1 ELSE r.count + 1 END,
			reset_at = CASE WHEN r.reset_at <= now() THEN excluded.reset_at ELSE r.reset_at END
		RETURNING count, EXTRACT(EPOCH FROM reset_at - now())::float8 AS seconds`,
		l.name+":"+key, l.per.Seconds()).Scan(&row).Error
	return row.Count, time.Duration(row.Seconds * float64(time.Second)), err
}

// Cleanup removes finished windows, and with them the client addresses in their keys, until ctx ends.
func Cleanup(ctx context.Context, every time.Duration) {
	ticker := time.NewTicker(every)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if err := removeExpired(ctx); err != nil && ctx.Err() == nil {
				slog.WarnContext(ctx, "rate limit cleanup failed", "error", err)
			}
		}
	}
}

// removeExpired skips rows that are in use, so copies of the API cleaning up together never wait for
// each other.
func removeExpired(ctx context.Context) error {
	return db.DB.WithContext(ctx).Exec(`
		DELETE FROM rate_limits WHERE key IN (
			SELECT key FROM rate_limits WHERE reset_at <= now() FOR UPDATE SKIP LOCKED)`).Error
}
