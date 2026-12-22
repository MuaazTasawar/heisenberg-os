package ratelimit

import (
	"sync"
	"time"
)

const maxTracked = 100_000

type window struct {
	count int
	reset time.Time
}

// memory is a fixed-window counter that only this process sees.
type memory struct {
	mu        sync.Mutex
	limit     int
	window    time.Duration
	now       func() time.Time
	hits      map[string]*window
	lastSweep time.Time
}

func newMemory(limit int, per time.Duration) *memory {
	return &memory{limit: limit, window: per, now: time.Now, hits: make(map[string]*window)}
}

func (m *memory) allow(key string) Decision {
	m.mu.Lock()
	defer m.mu.Unlock()

	now := m.now()
	m.sweep(now)

	w, ok := m.hits[key]
	if !ok || !now.Before(w.reset) {
		w = &window{reset: now.Add(m.window)}
		m.hits[key] = w
	}
	if w.count >= m.limit {
		return Decision{RetryAfter: w.reset.Sub(now)}
	}
	w.count++
	return Decision{Allowed: true, Remaining: m.limit - w.count}
}

// block refuses key until retryAfter has passed.
func (m *memory) block(key string, retryAfter time.Duration) {
	m.mu.Lock()
	defer m.mu.Unlock()
	now := m.now()
	m.sweep(now)
	m.hits[key] = &window{count: m.limit, reset: now.Add(retryAfter)}
}

// blocked returns how much longer key is refused, or 0. It does not count as a request.
func (m *memory) blocked(key string) time.Duration {
	m.mu.Lock()
	defer m.mu.Unlock()
	now := m.now()
	if w, ok := m.hits[key]; ok && w.count >= m.limit && now.Before(w.reset) {
		return w.reset.Sub(now)
	}
	return 0
}

// sweep drops expired windows, at most once per window, so the map cannot grow forever.
func (m *memory) sweep(now time.Time) {
	if now.Sub(m.lastSweep) < m.window && len(m.hits) < maxTracked {
		return
	}
	m.lastSweep = now
	for key, w := range m.hits {
		if !now.Before(w.reset) {
			delete(m.hits, key)
		}
	}
	if len(m.hits) >= maxTracked {
		m.hits = make(map[string]*window)
	}
}
