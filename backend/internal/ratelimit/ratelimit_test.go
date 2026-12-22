package ratelimit

import (
	"context"
	"os"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/models"
)

type fakeClock struct{ t time.Time }

func (f *fakeClock) now() time.Time          { return f.t }
func (f *fakeClock) advance(d time.Duration) { f.t = f.t.Add(d) }

func TestTheMemoryCounterAllowsThenBlocksThenResets(t *testing.T) {
	clock := &fakeClock{t: time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)}
	m := newMemory(3, time.Minute)
	m.now = clock.now

	for i, wantLeft := range []int{2, 1, 0} {
		if d := m.allow("a"); !d.Allowed || d.Remaining != wantLeft {
			t.Fatalf("request %d: %+v", i+1, d)
		}
	}
	if d := m.allow("a"); d.Allowed || d.Remaining != 0 || d.RetryAfter != time.Minute {
		t.Fatalf("4th request: %+v", d)
	}
	if d := m.allow("b"); !d.Allowed {
		t.Error("b must not be affected by a")
	}
	clock.advance(20 * time.Second)
	if d := m.allow("a"); d.RetryAfter != 40*time.Second {
		t.Errorf("retry-after should shrink to 40s, got %v", d.RetryAfter)
	}
	clock.advance(41 * time.Second)
	if d := m.allow("a"); !d.Allowed {
		t.Error("the window should have reset")
	}
}

func TestTheMemoryCounterForgetsExpiredClients(t *testing.T) {
	clock := &fakeClock{t: time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)}
	m := newMemory(5, time.Minute)
	m.now = clock.now
	for _, k := range []string{"a", "b", "c"} {
		m.allow(k)
	}
	clock.advance(2 * time.Minute)
	m.allow("d")
	if len(m.hits) != 1 {
		t.Errorf("expired entries should be swept, %d remain", len(m.hits))
	}
}

// openTestDB needs TEST_DATABASE_URL and works in a schema of its own.
func openTestDB(t *testing.T) {
	t.Helper()
	dsn := os.Getenv("TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TEST_DATABASE_URL is not set")
	}
	admin, err := db.Open(dsn)
	if err != nil {
		t.Fatal(err)
	}
	const schema = "ratelimit_test"
	if err := admin.Exec(`DROP SCHEMA IF EXISTS ` + schema + ` CASCADE`).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.EnsureSchema(admin, schema); err != nil {
		t.Fatal(err)
	}
	scoped, err := db.WithSchema(dsn, schema)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.Open(scoped)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Migrate(g); err != nil {
		t.Fatal(err)
	}
	closer(t, g.DB).SetMaxOpenConns(25) // as in production
	old := db.DB
	db.DB = g
	t.Cleanup(func() {
		db.DB = old
		admin.Exec(`DROP SCHEMA IF EXISTS ` + schema + ` CASCADE`)
		for _, c := range []interface{ Close() error }{closer(t, g.DB), closer(t, admin.DB)} {
			_ = c.Close()
		}
	})
}

func closer[T interface{ Close() error }](t *testing.T, get func() (T, error)) T {
	t.Helper()
	c, err := get()
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func TestCopiesOfTheAPIShareOneLimit(t *testing.T) {
	openTestDB(t)
	ctx := context.Background()
	copies := []*Limiter{New("login", 50, time.Minute), New("login", 50, time.Minute), New("login", 50, time.Minute)}

	var allowed atomic.Int32
	var wg sync.WaitGroup
	for i := range 200 {
		wg.Go(func() {
			if copies[i%len(copies)].Allow(ctx, "203.0.113.7").Allowed {
				allowed.Add(1)
			}
		})
	}
	wg.Wait()
	if allowed.Load() != 50 {
		t.Errorf("three copies together allowed %d requests, want 50", allowed.Load())
	}
	d := New("login", 50, time.Minute).Allow(ctx, "203.0.113.7")
	if d.Allowed || d.RetryAfter <= 0 || d.RetryAfter > time.Minute {
		t.Errorf("a copy that just started: %+v", d)
	}
	if d := copies[0].Allow(ctx, "198.51.100.1"); !d.Allowed || d.Remaining != 49 {
		t.Errorf("another client: %+v", d)
	}
	if d := New("legal", 5, time.Minute).Allow(ctx, "203.0.113.7"); !d.Allowed || d.Remaining != 4 {
		t.Errorf("another limiter: %+v", d)
	}
}

func TestAFinishedWindowStartsOverAndIsCleanedUp(t *testing.T) {
	openTestDB(t)
	ctx := context.Background()
	l := New("short", 1, 300*time.Millisecond)
	if !l.Allow(ctx, "a").Allowed || l.Allow(ctx, "a").Allowed {
		t.Fatal("one request, then none")
	}
	time.Sleep(400 * time.Millisecond)
	if !l.Allow(ctx, "a").Allowed {
		t.Error("the window should have reset")
	}

	New("long", 5, time.Hour).Allow(ctx, "a")
	time.Sleep(400 * time.Millisecond)
	if err := removeExpired(ctx); err != nil {
		t.Fatal(err)
	}
	var keys []string
	if err := db.DB.Model(&models.RateLimit{}).Pluck("key", &keys).Error; err != nil {
		t.Fatal(err)
	}
	if len(keys) != 1 || keys[0] != "long:a" {
		t.Errorf("only the running window should remain: %v", keys)
	}
}

func TestABlockedClientCostsNoDatabaseWork(t *testing.T) {
	openTestDB(t)
	ctx := context.Background()
	l := New("flood", 2, time.Minute)
	for range 100 {
		l.Allow(ctx, "a")
	}
	var row models.RateLimit
	if err := db.DB.Take(&row, "key = ?", "flood:a").Error; err != nil {
		t.Fatal(err)
	}
	if row.Count != 3 {
		t.Errorf("the database saw %d requests, want 3 (two allowed, one refused)", row.Count)
	}
}

func TestTheLimitHoldsWithoutTheDatabase(t *testing.T) {
	openTestDB(t)
	if err := db.DB.Exec("DROP TABLE rate_limits").Error; err != nil {
		t.Fatal(err)
	}
	l := New("fallback", 2, time.Minute)
	for i, want := range []bool{true, true, false} {
		if d := l.Allow(context.Background(), "a"); d.Allowed != want {
			t.Errorf("request %d: %+v", i+1, d)
		}
	}
}
