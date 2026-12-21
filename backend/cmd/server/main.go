package main

import (
	"context"
	"errors"
	"log"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/heisenberg-os/backend/internal/config"
	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/logging"
	"github.com/heisenberg-os/backend/internal/server"
	"github.com/joho/godotenv"
)

func fatal(message string, err error) {
	slog.Error(message, "error", err)
	os.Exit(1)
}

func main() {
	envErr := godotenv.Load()

	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("invalid configuration:\n%v", err)
	}
	logging.Setup(cfg, os.Stderr)
	if envErr != nil {
		slog.Info("no .env file found - using the process environment")
	}

	gdb, err := db.Connect(cfg)
	if err != nil {
		fatal("database", err)
	}
	if err := db.Migrate(gdb); err != nil {
		fatal("database", err)
	}
	slog.Info("database connected and migrated")

	if !cfg.SaulConfigured() {
		slog.Warn("Saul Goodman is offline: ANTHROPIC_API_KEY is not set")
	}
	if cfg.MLServiceURL == "" {
		slog.Warn("ML service disabled: built-in rules will be used")
	}

	srv := &http.Server{
		Addr:              net.JoinHostPort(cfg.Host, cfg.Port),
		Handler:           server.New(cfg),
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      cfg.WriteTimeout(),
		IdleTimeout:       120 * time.Second,
	}

	serverErr := make(chan error, 1)
	go func() {
		slog.Info("listening", "address", srv.Addr, "env", cfg.Env)
		serverErr <- srv.ListenAndServe()
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, os.Interrupt, syscall.SIGTERM)

	select {
	case err := <-serverErr:
		if !errors.Is(err, http.ErrServerClosed) {
			fatal("server stopped", err)
		}
	case sig := <-stop:
		slog.Info("shutting down", "signal", sig.String())
		ctx, cancel := context.WithTimeout(context.Background(), cfg.AnthropicTimeout+5*time.Second)
		defer cancel()
		if err := srv.Shutdown(ctx); err != nil {
			slog.Error("graceful shutdown failed", "error", err)
		}
	}

	if raw, err := gdb.DB(); err == nil {
		_ = raw.Close()
	}
	slog.Info("bye")
}
