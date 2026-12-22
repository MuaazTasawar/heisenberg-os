// Package logging sets up structured logs (log/slog) for the whole server: readable text while
// developing, one JSON object per line in production. Every record written with a request's
// context carries that request's id, so all lines of one request can be found together.
package logging

import (
	"context"
	"io"
	"log/slog"
	"time"

	"github.com/getsentry/sentry-go"
	"github.com/heisenberg-os/backend/internal/config"
)

type contextKey struct{}

// WithRequestID returns a context that carries the id of the request being served.
func WithRequestID(ctx context.Context, id string) context.Context {
	return context.WithValue(ctx, contextKey{}, id)
}

// RequestID returns the id stored by WithRequestID, or "".
func RequestID(ctx context.Context) string {
	id, _ := ctx.Value(contextKey{}).(string)
	return id
}

// New builds the logger described by cfg, writing to w.
func New(cfg *config.Config, w io.Writer) *slog.Logger {
	opts := &slog.HandlerOptions{Level: cfg.LogLevel}
	var h slog.Handler
	if cfg.LogFormat == "json" {
		h = slog.NewJSONHandler(w, opts)
	} else {
		h = slog.NewTextHandler(w, opts)
	}
	return slog.New(requestHandler{h})
}

// Setup makes New's logger the process-wide default. The standard log package is routed
// through it as well.
func Setup(cfg *config.Config, w io.Writer) { slog.SetDefault(New(cfg, w)) }

// ReportErrors sends every error the default logger writes, panics included, to Sentry as well. Call
// it after Setup. The returned function waits for reports that are still on their way.
func ReportErrors(options sentry.ClientOptions) (flush func(), err error) {
	client, err := sentry.NewClient(options)
	if err != nil {
		return nil, err
	}
	slog.SetDefault(slog.New(sentryHandler{Handler: slog.Default().Handler(), client: client}))
	return func() { client.Flush(3 * time.Second) }, nil
}

// sentryHandler passes every record on and reports the errors among them.
type sentryHandler struct {
	slog.Handler
	client *sentry.Client
	attrs  []slog.Attr
}

func (h sentryHandler) Handle(ctx context.Context, r slog.Record) error {
	if r.Level >= slog.LevelError {
		event := sentry.NewEvent()
		event.Level = sentry.LevelError
		event.Message = r.Message
		event.Timestamp = r.Time
		details := sentry.Context{}
		add := func(a slog.Attr) bool {
			details[a.Key] = a.Value.Resolve().String()
			return true
		}
		for _, a := range h.attrs {
			add(a)
		}
		r.Attrs(add)
		event.Contexts["details"] = details
		if id := RequestID(ctx); id != "" {
			event.Tags["request_id"] = id
		}
		h.client.CaptureEvent(event, nil, sentry.NewScope())
	}
	return h.Handler.Handle(ctx, r)
}

func (h sentryHandler) WithAttrs(attrs []slog.Attr) slog.Handler {
	h.Handler = h.Handler.WithAttrs(attrs)
	h.attrs = append(append([]slog.Attr{}, h.attrs...), attrs...)
	return h
}

func (h sentryHandler) WithGroup(name string) slog.Handler {
	h.Handler = h.Handler.WithGroup(name)
	return h
}

// requestHandler adds request_id from the context to every record.
type requestHandler struct{ slog.Handler }

func (h requestHandler) Handle(ctx context.Context, r slog.Record) error {
	if id := RequestID(ctx); id != "" {
		r.AddAttrs(slog.String("request_id", id))
	}
	return h.Handler.Handle(ctx, r)
}

func (h requestHandler) WithAttrs(attrs []slog.Attr) slog.Handler {
	return requestHandler{h.Handler.WithAttrs(attrs)}
}

func (h requestHandler) WithGroup(name string) slog.Handler {
	return requestHandler{h.Handler.WithGroup(name)}
}
