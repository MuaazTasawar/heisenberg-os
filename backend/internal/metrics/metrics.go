// Package metrics exposes the API's numbers in the Prometheus text format. They are served on a
// separate port that is never published to the internet (see METRICS_PORT).
package metrics

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"runtime"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/collectors"
	"github.com/prometheus/client_golang/prometheus/promhttp"
)

// Version is the release the binary was built from (set with -ldflags "-X ...metrics.Version=").
var Version = "dev"

// Registry holds every metric of this process. It is not the global default registry, so tests and
// libraries cannot add to it by accident.
var Registry = prometheus.NewRegistry()

var (
	requests = prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "http_requests_total",
		Help: "HTTP requests answered, by route template and status code.",
	}, []string{"method", "route", "status"})

	duration = prometheus.NewHistogramVec(prometheus.HistogramOpts{
		Name:    "http_request_duration_seconds",
		Help:    "Time taken to answer HTTP requests, by route template.",
		Buckets: []float64{.005, .01, .025, .05, .1, .25, .5, 1, 2.5, 5, 10, 30, 60},
	}, []string{"method", "route"})

	gameEvents = prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "heisenberg_game_events_total",
		Help: "Things players did or that happened to them.",
	}, []string{"event"})

	upstreamCalls = prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "heisenberg_upstream_requests_total",
		Help: "Calls to the services the API depends on, by outcome (ok or error).",
	}, []string{"upstream", "outcome"})

	upstreamDuration = prometheus.NewHistogramVec(prometheus.HistogramOpts{
		Name:    "heisenberg_upstream_request_duration_seconds",
		Help:    "Time taken by calls to the services the API depends on.",
		Buckets: []float64{.01, .05, .1, .25, .5, 1, 2.5, 5, 10, 30, 60, 120},
	}, []string{"upstream"})

	mails = prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "heisenberg_emails_total",
		Help: "Emails the API tried to send, by kind and outcome (sent or failed).",
	}, []string{"kind", "outcome"})

	buildInfo = prometheus.NewGaugeVec(prometheus.GaugeOpts{
		Name: "heisenberg_build_info",
		Help: "Always 1; the labels say which build is running.",
	}, []string{"version", "go_version"})
)

// Game events. Using the constants keeps the label values few and fixed.
const (
	EventRegistered     = "registered"
	EventCook           = "cook"
	EventFrontOpened    = "front_opened"
	EventLaunder        = "launder"
	EventFlagged        = "flagged_transfer"
	EventRaid           = "raid"
	EventTerritory      = "territory"
	EventConsult        = "saul_consult"
	EventAccountDeleted = "account_deleted"
	EventPasswordReset  = "password_reset"
	EventEmailVerified  = "email_verified"
	EventTwoFactorOn    = "two_factor_enabled"
	EventTwoFactorOff   = "two_factor_disabled"
	EventWrongCode      = "two_factor_wrong_code"
)

func init() {
	Registry.MustRegister(requests, duration, gameEvents, upstreamCalls, upstreamDuration, mails, buildInfo,
		collectors.NewGoCollector(), collectors.NewProcessCollector(collectors.ProcessCollectorOpts{}))
	buildInfo.WithLabelValues(Version, runtime.Version()).Set(1)
	// Start every series at zero, so rates and alerts work before the first event.
	for _, e := range []string{EventRegistered, EventCook, EventFrontOpened, EventLaunder, EventFlagged, EventRaid,
		EventTerritory, EventConsult, EventAccountDeleted, EventPasswordReset,
		EventEmailVerified, EventTwoFactorOn, EventTwoFactorOff, EventWrongCode} {
		gameEvents.WithLabelValues(e)
	}
	for _, u := range []string{"ml", "claude"} {
		upstreamCalls.WithLabelValues(u, "ok")
		upstreamCalls.WithLabelValues(u, "error")
	}
}

// Middleware counts and times every request. Routes are recorded by their template
// (/api/v1/legal/cases/:id), never by the actual path, so ids do not create new series.
func Middleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		c.Next()
		route := c.FullPath()
		if route == "" {
			route = "unmatched"
		}
		requests.WithLabelValues(c.Request.Method, route, strconv.Itoa(c.Writer.Status())).Inc()
		duration.WithLabelValues(c.Request.Method, route).Observe(time.Since(start).Seconds())
	}
}

// Event counts one game event.
func Event(name string) { gameEvents.WithLabelValues(name).Inc() }

// Upstream records one call to the ML service ("ml") or the Claude API ("claude"). A call the
// caller cancelled says nothing about the service and is not counted.
func Upstream(name string, start time.Time, err error) {
	if errors.Is(err, context.Canceled) {
		return
	}
	outcome := "ok"
	if err != nil {
		outcome = "error"
	}
	upstreamCalls.WithLabelValues(name, outcome).Inc()
	upstreamDuration.WithLabelValues(name).Observe(time.Since(start).Seconds())
}

// Mail records one email.
func Mail(kind string, err error) {
	outcome := "sent"
	if err != nil {
		outcome = "failed"
	}
	mails.WithLabelValues(kind, outcome).Inc()
}

// WatchDatabase adds the connection pool's numbers (open, in use, waits ...).
func WatchDatabase(db *sql.DB) {
	_ = Registry.Register(collectors.NewDBStatsCollector(db, "postgres"))
}

// Handler serves the metrics.
func Handler() http.Handler {
	return promhttp.HandlerFor(Registry, promhttp.HandlerOpts{Registry: Registry})
}
