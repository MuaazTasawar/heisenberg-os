package metrics

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
)

func scrape(t *testing.T) string {
	t.Helper()
	rec := httptest.NewRecorder()
	Handler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/metrics", nil))
	body, _ := io.ReadAll(rec.Body)
	if rec.Code != 200 {
		t.Fatalf("metrics: %d", rec.Code)
	}
	return string(body)
}

func TestRequestsAreCountedByRouteTemplate(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(Middleware())
	r.GET("/api/v1/legal/cases/:id", func(c *gin.Context) { c.Status(http.StatusTeapot) })
	for _, path := range []string{"/api/v1/legal/cases/1", "/api/v1/legal/cases/2", "/nowhere"} {
		r.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, path, nil))
	}

	out := scrape(t)
	for _, want := range []string{
		`http_requests_total{method="GET",route="/api/v1/legal/cases/:id",status="418"} 2`,
		`http_requests_total{method="GET",route="unmatched",status="404"} 1`,
		`http_request_duration_seconds_count{method="GET",route="/api/v1/legal/cases/:id"} 2`,
	} {
		if !strings.Contains(out, want) {
			t.Errorf("missing %s", want)
		}
	}
	if strings.Contains(out, "cases/1") {
		t.Error("actual paths must not become labels")
	}
}

func TestEventsUpstreamsAndMailAreCounted(t *testing.T) {
	before := scrape(t)
	if !strings.Contains(before, `heisenberg_game_events_total{event="raid"} 0`) ||
		!strings.Contains(before, `heisenberg_upstream_requests_total{outcome="error",upstream="claude"} 0`) {
		t.Error("the series must exist at zero before anything happens")
	}

	Event(EventRaid)
	Upstream("claude", time.Now(), errors.New("overloaded"))
	Upstream("ml", time.Now(), nil)
	Upstream("ml", time.Now(), context.Canceled) // the player gave up: not the service's fault
	Mail("password_reset", nil)

	out := scrape(t)
	for _, want := range []string{
		`heisenberg_game_events_total{event="raid"} 1`,
		`heisenberg_upstream_requests_total{outcome="error",upstream="claude"} 1`,
		`heisenberg_upstream_requests_total{outcome="ok",upstream="ml"} 1`,
		`heisenberg_upstream_request_duration_seconds_count{upstream="ml"} 1`,
		`heisenberg_emails_total{kind="password_reset",outcome="sent"} 1`,
		`heisenberg_build_info{`,
		`go_goroutines`,
	} {
		if !strings.Contains(out, want) {
			t.Errorf("missing %s", want)
		}
	}
}
