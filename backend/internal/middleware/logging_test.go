package middleware

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/heisenberg-os/backend/internal/auth"
	"github.com/heisenberg-os/backend/internal/config"
	"github.com/heisenberg-os/backend/internal/logging"
)

// anySession accepts every session, for the tests that are about the token itself.
func anySession(context.Context, uint, int) error { return nil }

// captureLogs sends the default logger to a buffer for one test.
func captureLogs(t *testing.T) *bytes.Buffer {
	t.Helper()
	var buf bytes.Buffer
	previous := slog.Default()
	logging.Setup(config.Defaults(), &buf)
	t.Cleanup(func() { slog.SetDefault(previous) })
	return &buf
}

func TestJWTAsksWhetherTheSessionStillStands(t *testing.T) {
	captureLogs(t)
	for _, tc := range []struct {
		err     error
		status  int
		message string
	}{
		{nil, http.StatusOK, `"user":42`},
		{auth.ErrUserNotFound, http.StatusUnauthorized, "this account no longer exists"},
		{auth.ErrSessionRevoked, http.StatusUnauthorized, "this session has ended"},
		{errors.New("connection refused"), http.StatusServiceUnavailable, "could not check your session"},
	} {
		r := newRouter(JWTAuth(testConfig(), func(_ context.Context, id uint, version int) error {
			if id != 42 || version != 0 {
				t.Errorf("asked about user %d version %d", id, version)
			}
			return tc.err
		}))
		w := send(r, http.MethodGet, "", bearer(validToken(t)))
		if w.Code != tc.status || !strings.Contains(w.Body.String(), tc.message) || strings.Contains(w.Body.String(), "refused") {
			t.Errorf("%v: HTTP %d %s", tc.err, w.Code, w.Body.String())
		}
	}
}

func TestRequestIDIsCreatedOrReused(t *testing.T) {
	r := newRouter(RequestID())
	first := send(r, http.MethodGet, "", nil).Header().Get(RequestIDHeader)
	second := send(r, http.MethodGet, "", nil).Header().Get(RequestIDHeader)
	if len(first) != 24 || first == second {
		t.Errorf("ids must be random: %q %q", first, second)
	}

	with := func(id string) string {
		w := send(r, http.MethodGet, "", func(req *http.Request) { req.Header.Set(RequestIDHeader, id) })
		return w.Header().Get(RequestIDHeader)
	}
	if got := with("proxy-42"); got != "proxy-42" {
		t.Errorf("a proxy's id should be kept, got %q", got)
	}
	for _, bad := range []string{"has space", "new\tline", "<script>", strings.Repeat("a", 65)} {
		if got := with(bad); got == bad || len(got) != 24 {
			t.Errorf("%q must be replaced, got %q", bad, got)
		}
	}
}

func TestAccessLogHasTheEssentialsButNoQueryString(t *testing.T) {
	buf := captureLogs(t)
	r := newRouter(RequestID(), AccessLog("/quiet"))
	r.GET("/quiet", func(c *gin.Context) { c.Status(http.StatusOK) })

	send(r, http.MethodGet, "", func(req *http.Request) {
		req.Header.Set(RequestIDHeader, "id-1")
		req.URL.RawQuery = "token=secret"
	})
	out := buf.String()
	for _, want := range []string{"method=GET", "path=/x", "status=200", "duration_ms=", "client_ip=", "request_id=id-1"} {
		if !strings.Contains(out, want) {
			t.Errorf("missing %q in %s", want, out)
		}
	}
	if strings.Contains(out, "secret") {
		t.Errorf("the query string must not be logged: %s", out)
	}

	buf.Reset()
	send(r, http.MethodGet, "", func(req *http.Request) { req.URL.Path = "/quiet" })
	if buf.Len() != 0 {
		t.Errorf("a skipped path was logged: %s", buf.String())
	}
}

func TestAPanicBecomesALoggedPlain500(t *testing.T) {
	buf := captureLogs(t)
	r := newRouter(RequestID(), AccessLog(), Recover())
	r.GET("/boom", func(*gin.Context) { panic("the lab exploded") })

	w := send(r, http.MethodGet, "", func(req *http.Request) { req.URL.Path = "/boom" })
	if w.Code != http.StatusInternalServerError || !strings.Contains(w.Body.String(), "something went wrong") ||
		strings.Contains(w.Body.String(), "exploded") {
		t.Errorf("HTTP %d %s", w.Code, w.Body.String())
	}
	out := buf.String()
	if !strings.Contains(out, "the lab exploded") || !strings.Contains(out, "logging_test.go") || !strings.Contains(out, "status=500") {
		t.Errorf("the panic, its stack and the 500 must be logged: %s", out)
	}
}
