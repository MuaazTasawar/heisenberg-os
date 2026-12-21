package logging

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"strings"
	"testing"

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
