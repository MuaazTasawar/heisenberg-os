package logging

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"testing"

	"github.com/getsentry/sentry-go"
	"github.com/heisenberg-os/backend/internal/config"
)

func TestJSONRecordsCarryTheRequestID(t *testing.T) {
	cfg := config.Defaults()
	cfg.LogFormat = "json"
	var buf bytes.Buffer
	logger := New(cfg, &buf).With("component", "test")

	logger.ErrorContext(WithRequestID(context.Background(), "abc-123"), "it broke", "error", "boom")

	var record map[string]any
	if err := json.Unmarshal(buf.Bytes(), &record); err != nil {
		t.Fatalf("not one JSON object: %v\n%s", err, buf.String())
	}
	for key, want := range map[string]string{
		"level": "ERROR", "msg": "it broke", "error": "boom", "request_id": "abc-123", "component": "test",
	} {
		if record[key] != want {
			t.Errorf("%s = %v, want %q", key, record[key], want)
		}
	}
}

func TestTextFormatWithoutARequest(t *testing.T) {
	var buf bytes.Buffer
	New(config.Defaults(), &buf).Info("hello")
	if out := buf.String(); !strings.Contains(out, "msg=hello") || strings.Contains(out, "request_id") {
		t.Errorf("unexpected record: %s", out)
	}
}

func TestTheLevelFilters(t *testing.T) {
	cfg := config.Defaults()
	cfg.LogLevel = slog.LevelWarn
	var buf bytes.Buffer
	logger := New(cfg, &buf)
	logger.Info("quiet")
	logger.Warn("loud")
	if out := buf.String(); strings.Contains(out, "quiet") || !strings.Contains(out, "loud") {
		t.Errorf("the level is not respected: %s", out)
	}
}

func TestErrorsAreReportedToSentry(t *testing.T) {
	old := slog.Default()
	t.Cleanup(func() { slog.SetDefault(old) })
	var buf bytes.Buffer
	Setup(config.Defaults(), &buf)

	reports := &sentry.MockTransport{}
	flush, err := ReportErrors(sentry.ClientOptions{Dsn: "https://key@errors.example.com/1", Transport: reports})
	if err != nil {
		t.Fatal(err)
	}
	slog.Info("all good")
	slog.With("component", "lab").ErrorContext(WithRequestID(context.Background(), "abc-123"), "it broke", "error", errors.New("boom"))
	flush()

	events := reports.Events()
	if len(events) != 1 {
		t.Fatalf("%d reports, want only the error", len(events))
	}
	e := events[0]
	if e.Message != "it broke" || e.Tags["request_id"] != "abc-123" || e.Contexts["details"]["error"] != "boom" || e.Contexts["details"]["component"] != "lab" {
		t.Errorf("report: %q %v %v", e.Message, e.Tags, e.Contexts["details"])
	}
	if out := buf.String(); !strings.Contains(out, "all good") || !strings.Contains(out, "it broke") {
		t.Errorf("the log still gets everything: %s", out)
	}
	if _, err := ReportErrors(sentry.ClientOptions{Dsn: "nonsense"}); err == nil {
		t.Error("a wrong DSN is an error")
	}
}
