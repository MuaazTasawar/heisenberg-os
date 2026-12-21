package server

import (
	"net/http"
	"sync"
	"testing"

	"github.com/heisenberg-os/backend/internal/auth"
	"github.com/heisenberg-os/backend/internal/config"
)

// Sessions are stateless tokens, so ending one early depends on the version check in the
// middleware. These tests prove it from the outside.

const sessionEnded = "this session has ended - sign in again"

func TestSignOutEverywhereEndsEverySession(t *testing.T) {
	a := newAPI(t)
	browser, p := a.newPlayer()
	phone := a.client(false)
	bearer := "Bearer " + phone.login(t, p).Token
	bystander, _ := a.newPlayer()
	want(t, phone.get("/api/v1/auth/me", "Authorization", bearer), 200, "")

	r := want(t, browser.post("/api/v1/auth/logout-all", nil), 200, "Every burner phone is in the river")
	if cookies := (&http.Response{Header: r.Header}).Cookies(); len(cookies) != 1 || cookies[0].Name != auth.CookieName || cookies[0].MaxAge >= 0 {
		t.Errorf("the cookie must be cleared: %+v", cookies)
	}

	wantError(t, phone.get("/api/v1/game/state", "Authorization", bearer), 401, sessionEnded)
	wantError(t, phone.get("/api/v1/auth/me", "Authorization", "Bearer "+p.Token), 401, sessionEnded)
	want(t, bystander.get("/api/v1/auth/me"), 200, "")

	// signing in again starts a session that works
	want(t, phone.get("/api/v1/auth/me", "Authorization", "Bearer "+phone.login(t, p).Token), 200, "")
}

func TestChangingThePassword(t *testing.T) {
	a := newAPI(t)
	browser, p := a.newPlayer()
	phone := a.client(false)
	bearer := "Bearer " + phone.login(t, p).Token
	const next = "better-call-saul"
	change := func(current, replacement string) result {
		return browser.post("/api/v1/auth/password", map[string]string{"current_password": current, "new_password": replacement})
	}

	// nothing changes while the request is wrong, and the session survives every mistake
	wantError(t, change("not-the-password", next), 403, "the current password is wrong")
	wantError(t, change(password, "short"), 400, "new password must be at least 8 characters")
	wantError(t, change(password, password), 400, "the new password must be different from the current one")
	wantError(t, browser.post("/api/v1/auth/password", `{}`), 400, "current_password is required; new_password is required")
	want(t, phone.get("/api/v1/auth/me", "Authorization", bearer), 200, "")

	// this browser stays signed in with a new cookie, the phone is signed out
	if token, _ := want(t, change(password, next), 200, "New combination, same safe").data(t)["token"].(string); token == "" {
		t.Error("a client that uses tokens needs the new one")
	}
	want(t, browser.get("/api/v1/auth/me"), 200, "")
	wantError(t, phone.get("/api/v1/auth/me", "Authorization", bearer), 401, sessionEnded)

	// only the new password works from now on
	login := func(secret string) result {
		return phone.post("/api/v1/auth/login", map[string]string{"email": p.Email, "password": secret})
	}
	wantError(t, login(password), 401, "invalid email or password")
	want(t, login(next), 200, "")
}

func TestSimultaneousPasswordChangesHaveOneWinner(t *testing.T) {
	a := newAPI(t)
	c, p := a.newPlayer()
	id := uint(want(t, c.get("/api/v1/auth/me"), 200, "").data(t)["id"].(float64))

	candidates := []string{"candidate-one", "candidate-two", "candidate-three", "candidate-four"}
	errs := make([]error, len(candidates))
	var wg sync.WaitGroup
	for i, candidate := range candidates {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, errs[i] = auth.ChangePassword(id, password, candidate)
		}()
	}
	wg.Wait()

	winner := ""
	for i, err := range errs {
		if err == nil {
			if winner != "" {
				t.Fatal("two changes succeeded")
			}
			winner = candidates[i]
		}
	}
	if winner == "" {
		t.Fatalf("nobody won: %v", errs)
	}
	if _, err := auth.Login(p.Email, winner); err != nil {
		t.Errorf("the winner's password does not work: %v", err)
	}
}

func TestPasswordGuessingSharesTheSignInLimit(t *testing.T) {
	a := newAPI(t, func(cfg *config.Config) { cfg.RateAuthPerMin = 3 })
	c, _ := a.newPlayer() // uses two of the three
	guess := map[string]string{"current_password": "wrong-guess", "new_password": "whatever-123"}
	if r := c.post("/api/v1/auth/password", guess); r.Status != 403 {
		t.Fatalf("first guess: HTTP %d %s", r.Status, r.Raw)
	}
	if r := c.post("/api/v1/auth/password", guess); r.Status != 429 {
		t.Errorf("second guess: HTTP %d, want 429", r.Status)
	}
}

func TestBrowsersMayReadRetryAfterAndTheRequestID(t *testing.T) {
	a := newAPI(t)
	r := a.client(false).get("/api/v1/stats", "Origin", allowedOrigin)
	if got := r.Header.Get("Access-Control-Expose-Headers"); got != "Retry-After,X-Request-Id" {
		t.Errorf("exposed headers: %q", got)
	}
	if r.Header.Get("X-Request-ID") == "" {
		t.Error("every answer carries a request id")
	}
}
