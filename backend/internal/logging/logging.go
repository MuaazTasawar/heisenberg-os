// Package logging sets up structured logs (log/slog) for the whole server: readable text while
// developing, one JSON object per line in production. Every record written with a request's
// context carries that request's id, so all lines of one request can be found together.
package logging

import (
	"context"
	"io"
	"log/slog"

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
