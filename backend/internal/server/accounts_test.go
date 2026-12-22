package server

import (
	"context"
	"regexp"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/heisenberg-os/backend/internal/config"
	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/mail"
	"github.com/heisenberg-os/backend/internal/models"
)

// outbox catches the emails the API sends.
type outbox struct {
	mu   sync.Mutex
	sent []mail.Message
	got  chan mail.Message
	// verify gets the verification emails, which every registration sends.
	verify chan mail.Message
}

func (o *outbox) Send(_ context.Context, m mail.Message) error {
	o.mu.Lock()
	o.sent = append(o.sent, m)
	o.mu.Unlock()
	if strings.HasPrefix(m.Subject, "Verify") {
		o.verify <- m
	} else {
		o.got <- m
	}
	return nil
}

// withOutbox makes the API under test send its emails to a fake mail server.
func withOutbox(t *testing.T) *outbox {
	t.Helper()
	box := &outbox{got: make(chan mail.Message, 10), verify: make(chan mail.Message, 10)}
	old := NewMailer
	NewMailer = func(*config.Config) mail.Sender { return box }
	t.Cleanup(func() { NewMailer = old })
	return box
}

func (o *outbox) next(t *testing.T) mail.Message {
	t.Helper()
	select {
	case m := <-o.got:
		return m
	case <-time.After(5 * time.Second):
		t.Fatal("no email was sent")
		return mail.Message{}
	}
}

func (o *outbox) none(t *testing.T) {
	t.Helper()
	select {
	case m := <-o.got:
		t.Fatalf("no email expected, got one to %s", m.To)
	case <-time.After(300 * time.Millisecond):
	}
}

var resetLink = regexp.MustCompile(`https://game\.example\.com/reset-password#token=([A-Za-z0-9_-]+)`)

func TestPasswordResetByEmail(t *testing.T) {
	box := withOutbox(t)
	a := newAPI(t, func(c *config.Config) { c.PublicWebURL = "https://game.example.com" })
	browser, p := a.newPlayer()
	visitor := a.client(false)
	ask := func(email string) result {
		return visitor.post("/api/v1/auth/password-reset", map[string]string{"email": email})
	}
	const accepted = "If that email has an account, a reset link is on its way"

	// an unknown address gets the same answer, and no email goes out
	want(t, ask("nobody-"+p.Email), 202, accepted)
	box.none(t)

	want(t, ask(strings.ToUpper(p.Email)), 202, accepted)
	m := box.next(t)
	if m.To != p.Email || !strings.Contains(m.Text, "30 minutes") || !strings.Contains(m.Text, "Heisenberg") {
		t.Errorf("unexpected email: %+v", m)
	}
	match := resetLink.FindStringSubmatch(m.Text)
	if match == nil {
		t.Fatalf("no reset link in: %s", m.Text)
	}
	token := match[1]

	// asking again right away sends nothing: nobody can flood an inbox
	want(t, ask(p.Email), 202, accepted)
	box.none(t)

	confirm := func(tok, pw string) result {
		return visitor.post("/api/v1/auth/password-reset/confirm", map[string]string{"token": tok, "new_password": pw})
	}
	const invalid = "this reset link is invalid, expired or already used - ask for a new one"
	wantError(t, confirm(strings.Repeat("x", 43), "brand-new-secret"), 400, invalid)
	wantError(t, confirm(token, "short"), 400, "new password must be at least 8 characters")
	want(t, browser.get("/api/v1/auth/me"), 200, "")

	want(t, confirm(token, "brand-new-secret"), 200, "New combination, same safe. Sign in with it.")
	wantError(t, browser.get("/api/v1/auth/me"), 401, sessionEnded)
	wantError(t, visitor.post("/api/v1/auth/login", map[string]string{"email": p.Email, "password": password}), 401, "invalid email or password")
	want(t, visitor.post("/api/v1/auth/login", map[string]string{"email": p.Email, "password": "brand-new-secret"}), 200, "")
	wantError(t, confirm(token, "another-new-secret"), 400, invalid) // a link works once
}

func TestAResetLinkExpiresAndOnlyTheNewestWorks(t *testing.T) {
	box := withOutbox(t)
	a := newAPI(t, func(c *config.Config) { c.PublicWebURL = "https://game.example.com" })
	_, p := a.newPlayer()
	visitor := a.client(false)
	ask := func() string {
		want(t, visitor.post("/api/v1/auth/password-reset", map[string]string{"email": p.Email}), 202, "")
		return resetLink.FindStringSubmatch(box.next(t).Text)[1]
	}
	var userID uint
	db.DB.Model(&models.User{}).Where("email = ?", p.Email).Pluck("id", &userID)
	age := func(d time.Duration) {
		db.DB.Model(&models.PasswordReset{}).Where("user_id = ?", userID).
			Updates(map[string]any{"created_at": time.Now().Add(-d), "expires_at": time.Now().Add(30*time.Minute - d)})
	}
	confirm := func(tok string) result {
		return visitor.post("/api/v1/auth/password-reset/confirm", map[string]string{"token": tok, "new_password": "brand-new-secret"})
	}

	first := ask()
	age(2 * time.Minute)
	second := ask()
	wantError(t, confirm(first), 400, "this reset link is invalid, expired or already used - ask for a new one")

	age(31 * time.Minute)
	wantError(t, confirm(second), 400, "this reset link is invalid, expired or already used - ask for a new one")
}

func TestPasswordResetWithoutAMailServer(t *testing.T) {
	old := NewMailer
	NewMailer = func(*config.Config) mail.Sender { return nil }
	t.Cleanup(func() { NewMailer = old })
	a := newAPI(t)
	wantError(t, a.client(false).post("/api/v1/auth/password-reset", map[string]string{"email": "walter@example.com"}),
		503, "password reset by email is not available on this server")
}

func TestDeletingTheAccountRemovesEverything(t *testing.T) {
	a := newAPI(t)
	c, p := a.newPlayer()
	phone := a.client(false)
	bearer := "Bearer " + phone.login(t, p).Token
	want(t, c.post("/api/v1/empire/cook", map[string]float64{"effort": 8}), 200, "")
	front := want(t, c.post("/api/v1/empire/front", map[string]string{"name": "A1A Car Wash", "type": "car_wash"}), 201, "").data(t)
	want(t, c.post("/api/v1/launder", map[string]any{"amount": 1000, "business_id": front["id"]}), 200, "")
	want(t, c.post("/api/v1/legal/consult", map[string]string{"charge": "Money laundering"}), 200, "")
	me := want(t, c.get("/api/v1/auth/me"), 200, "").data(t)
	userID := uint(me["id"].(float64))
	var empireID uint
	db.DB.Model(&models.Empire{}).Where("user_id = ?", userID).Pluck("id", &empireID)

	del := func(pw string) result {
		return c.do("DELETE", "/api/v1/auth/account", map[string]string{"password": pw})
	}
	wantError(t, del("not-the-password"), 403, "the password is wrong")
	wantError(t, c.do("DELETE", "/api/v1/auth/account", `{}`), 400, "password is required")
	want(t, c.get("/api/v1/auth/me"), 200, "")

	want(t, del(password), 200, "Gone. Like you were never here.")
	wantError(t, c.get("/api/v1/auth/me"), 401, "authentication required") // the cookie is gone
	wantError(t, phone.get("/api/v1/auth/me", "Authorization", bearer), 401, "this account no longer exists")
	wantError(t, phone.post("/api/v1/auth/login", map[string]string{"email": p.Email, "password": password}), 401, "invalid email or password")

	for table, query := range map[string]string{
		"users":            "SELECT count(*) FROM users WHERE id = ?",
		"empires":          "SELECT count(*) FROM empires WHERE id = ?",
		"front_businesses": "SELECT count(*) FROM front_businesses WHERE empire_id = ?",
		"transactions":     "SELECT count(*) FROM transactions WHERE empire_id = ?",
		"legal_cases":      "SELECT count(*) FROM legal_cases WHERE empire_id = ?",
		"dea_threats":      "SELECT count(*) FROM dea_threats WHERE empire_id = ?",
	} {
		id := empireID
		if table == "users" {
			id = userID
		}
		var n int64
		db.DB.Raw(query, id).Scan(&n) // raw SQL: soft-deleted rows count too
		if n != 0 {
			t.Errorf("%d rows left in %s", n, table)
		}
	}

	// the name and the email are free again
	again := a.client(true)
	want(t, again.post("/api/v1/auth/register", map[string]string{"username": p.Username, "email": p.Email, "password": password}), 201, "")
}

func TestExportingTheAccount(t *testing.T) {
	a := newAPI(t)
	c, p := a.newPlayer()
	want(t, c.post("/api/v1/empire/cook", map[string]float64{"effort": 8}), 200, "")
	r := want(t, c.get("/api/v1/auth/account/export"), 200, "Everything we have on you")
	if r.Header.Get("Content-Disposition") == "" || r.Header.Get("Cache-Control") != "no-store" {
		t.Errorf("headers: %v", r.Header)
	}
	data := r.data(t)
	account := data["account"].(map[string]any)
	if account["email"] != p.Email || data["empire"] == nil || data["transactions"] == nil {
		t.Errorf("export: %s", r.Raw)
	}
	if strings.Contains(r.Raw, "password") || strings.Contains(r.Raw, "$2a$") {
		t.Error("the password hash must never be exported")
	}
}

func TestTheLeaderboard(t *testing.T) {
	a := newAPI(t)
	c, _ := a.newPlayer()
	visitor := a.client(false)

	board := want(t, visitor.get("/api/v1/leaderboard"), 200, "The kingpins")
	if board.Header.Get("Cache-Control") != "public, max-age=30" {
		t.Errorf("cache header: %q", board.Header.Get("Cache-Control"))
	}
	if d := board.data(t); d["entries"] == nil || d["max_territories"].(float64) != 10 {
		t.Errorf("leaderboard: %s", board.Raw)
	}
	if strings.Contains(board.Raw, "@example.com") || strings.Contains(board.Raw, `"username"`) {
		t.Error("the leaderboard must not reveal accounts")
	}

	standing := want(t, c.get("/api/v1/leaderboard/me"), 200, "Where you stand").data(t)
	players := standing["players"].(float64)
	if rank, ok := standing["rank"].(float64); !ok || rank < 1 || rank > players || standing["hidden"] != false {
		t.Errorf("standing: %v", standing)
	}

	hidden := want(t, c.do("PATCH", "/api/v1/auth/me", map[string]bool{"leaderboard_hidden": true}), 200, "Preferences saved").data(t)
	if hidden["leaderboard_hidden"] != true {
		t.Errorf("preferences: %v", hidden)
	}
	standing = want(t, c.get("/api/v1/leaderboard/me"), 200, "").data(t)
	if standing["rank"] != nil || standing["hidden"] != true || standing["players"].(float64) != players-1 {
		t.Errorf("a hidden player has no rank and is not counted: %v", standing)
	}
	wantError(t, c.do("PATCH", "/api/v1/auth/me", `{}`), 400, "leaderboard_hidden is required")
}
