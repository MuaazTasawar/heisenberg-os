package server

import (
	"crypto/hmac"
	"crypto/sha1"
	"encoding/base32"
	"encoding/binary"
	"fmt"
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/heisenberg-os/backend/internal/config"
	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/mail"
	"github.com/heisenberg-os/backend/internal/models"
)

func (o *outbox) verification(t *testing.T) mail.Message {
	t.Helper()
	select {
	case m := <-o.verify:
		return m
	case <-time.After(5 * time.Second):
		t.Fatal("no verification email was sent")
		return mail.Message{}
	}
}

var verifyLink = regexp.MustCompile(`https://game\.example\.com/verify-email#token=([A-Za-z0-9_.-]+)`)

func verifyToken(t *testing.T, m mail.Message) string {
	t.Helper()
	match := verifyLink.FindStringSubmatch(m.Text)
	if match == nil {
		t.Fatalf("no link in: %s", m.Text)
	}
	return match[1]
}

func TestVerifyingTheEmailAddress(t *testing.T) {
	box := withOutbox(t)
	a := newAPI(t, func(c *config.Config) { c.PublicWebURL = "https://game.example.com"; c.RequireVerifiedEmail = true })
	c, p := a.newPlayer()
	m := box.verification(t)
	if m.To != p.Email || !strings.Contains(m.Text, "48 hours") {
		t.Errorf("email: %+v", m)
	}
	if me := c.get("/api/v1/auth/me").data(t); me["email_unverified"] != true || me["email_verified_at"] != nil {
		t.Errorf("before: %v", me)
	}
	consult := func() result { return c.post("/api/v1/legal/consult", map[string]string{"charge": "Fraud"}) }
	wantError(t, consult(), 403, "verify your email address first")

	visitor := a.client(false)
	verify := func(token string) result {
		return visitor.post("/api/v1/auth/verify-email", map[string]string{"token": token})
	}
	const invalid = "this verification link is invalid or expired - ask for a new one"
	wantError(t, verify("nonsense"), 400, invalid)
	wantError(t, verify(p.Token), 400, invalid) // a session token is not a verification link

	token := verifyToken(t, m)
	if r := visitor.get("/api/v1/auth/me", "Authorization", "Bearer "+token); r.Status != 401 {
		t.Errorf("a verification link must not work as a session: %d", r.Status)
	}
	want(t, verify(token), 200, "Email verified. We know where to find you.")
	want(t, verify(token), 200, "") // opening it twice is fine
	if me := c.get("/api/v1/auth/me").data(t); me["email_unverified"] != false || me["email_verified_at"] == nil {
		t.Errorf("after: %v", me)
	}
	want(t, consult(), 200, "Better call Saul")
	wantError(t, c.post("/api/v1/auth/verify-email/resend", nil), 409, "your email address is already verified")
}

func TestResendingTheVerification(t *testing.T) {
	box := withOutbox(t)
	a := newAPI(t, func(c *config.Config) { c.PublicWebURL = "https://game.example.com" })
	c, _ := a.newPlayer()
	box.verification(t)
	for range 3 {
		want(t, c.post("/api/v1/auth/verify-email/resend", nil), 202, "A new link is on its way")
		box.verification(t)
	}
	if r := c.post("/api/v1/auth/verify-email/resend", nil); r.Status != 429 || r.Header.Get("Retry-After") == "" {
		t.Errorf("the fourth email within an hour: %d %s", r.Status, r.Raw)
	}
}

func TestWithoutAMailServerNobodyIsAskedToVerify(t *testing.T) {
	a := newAPI(t)
	c, _ := a.newPlayer()
	if me := c.get("/api/v1/auth/me").data(t); me["email_unverified"] != false {
		t.Errorf("me: %v", me)
	}
	wantError(t, c.post("/api/v1/auth/verify-email/resend", nil), 503, "this server cannot send email")
	want(t, c.post("/api/v1/legal/consult", map[string]string{"charge": "Fraud"}), 200, "Better call Saul")
}

// authenticator is an independent TOTP implementation: what the player's phone does.
func authenticator(t *testing.T, secret string, at time.Time) string {
	t.Helper()
	key, err := base32.StdEncoding.WithPadding(base32.NoPadding).DecodeString(secret)
	if err != nil {
		t.Fatal(err)
	}
	var counter [8]byte
	binary.BigEndian.PutUint64(counter[:], uint64(at.Unix()/30))
	mac := hmac.New(sha1.New, key)
	mac.Write(counter[:])
	sum := mac.Sum(nil)
	o := sum[19] & 15
	return fmt.Sprintf("%06d", (binary.BigEndian.Uint32(sum[o:o+4])&0x7fffffff)%1_000_000)
}

// withTwoFactor registers a player and turns two-factor sign-in on.
func withTwoFactor(t *testing.T, a *api) (c *client, p player, secret string, recovery []string) {
	t.Helper()
	c, p = a.newPlayer()
	setup := want(t, c.post("/api/v1/auth/2fa/setup", map[string]string{"password": password}), 200, "").data(t)
	secret = setup["secret"].(string)
	if uri := setup["otpauth_url"].(string); !strings.HasPrefix(uri, "otpauth://totp/") || !strings.Contains(uri, secret) {
		t.Errorf("uri: %s", uri)
	}
	// Nothing changes until the player proves that their app works.
	a.client(false).login(t, p)

	enabled := want(t, c.post("/api/v1/auth/2fa/enable", map[string]string{"code": authenticator(t, secret, time.Now())}), 200, "").data(t)
	for _, code := range enabled["recovery_codes"].([]any) {
		recovery = append(recovery, code.(string))
	}
	return c, p, secret, recovery
}

func TestSigningInWithTwoFactor(t *testing.T) {
	a := newAPI(t)
	c, p, secret, recovery := withTwoFactor(t, a)
	if len(recovery) != 10 {
		t.Fatalf("recovery codes: %v", recovery)
	}
	if me := c.get("/api/v1/auth/me").data(t); me["two_factor_enabled_at"] == nil || me["recovery_codes_left"] != 10.0 {
		t.Errorf("me: %v", me)
	}

	visitor := a.client(true)
	password1 := func() string {
		r := want(t, visitor.post("/api/v1/auth/login", map[string]string{"email": p.Email, "password": password}), 200, "Who else knows about this?")
		data := r.data(t)
		if data["two_factor_required"] != true || data["token"] != nil || r.Header.Get("Set-Cookie") != "" {
			t.Fatalf("the password alone must not start a session: %s", r.Raw)
		}
		return data["challenge"].(string)
	}
	finish := func(challenge, code string) result {
		return visitor.post("/api/v1/auth/login/2fa", map[string]string{"challenge": challenge, "code": code})
	}

	challenge := password1()
	if r := visitor.get("/api/v1/auth/me", "Authorization", "Bearer "+challenge); r.Status != 401 {
		t.Errorf("a challenge must not work as a session: %d", r.Status)
	}
	wantError(t, finish("nonsense", "123456"), 401, "this sign-in took too long - enter your password again")
	// The code that turned it on was used up. The app's next code is already accepted.
	wantError(t, finish(challenge, authenticator(t, secret, time.Now())), 403, "that code is wrong or was already used")
	next := authenticator(t, secret, time.Now().Add(30*time.Second))
	want(t, finish(challenge, next[:3]+" "+next[3:]), 200, "I am the one who knocks")
	want(t, visitor.get("/api/v1/auth/me"), 200, "")

	// A recovery code works once, however it is typed.
	challenge = password1()
	want(t, finish(challenge, strings.ToLower(strings.ReplaceAll(recovery[0], "-", " "))), 200, "I am the one who knocks")
	wantError(t, finish(challenge, recovery[0]), 403, "that code is wrong or was already used")
	if me := visitor.get("/api/v1/auth/me").data(t); me["recovery_codes_left"] != 9.0 {
		t.Errorf("codes left: %v", me["recovery_codes_left"])
	}
}

func TestTwoFactorCodesCannotBeGuessed(t *testing.T) {
	a := newAPI(t)
	_, p, _, recovery := withTwoFactor(t, a) // one of the five attempts
	visitor := a.client(false)
	challenge := visitor.post("/api/v1/auth/login", map[string]string{"email": p.Email, "password": password}).data(t)["challenge"].(string)
	try := func(code string) result {
		return visitor.post("/api/v1/auth/login/2fa", map[string]string{"challenge": challenge, "code": code})
	}
	for range 4 {
		if r := try("000000"); r.Status != 403 {
			t.Fatalf("a wrong code: %d %s", r.Status, r.Raw)
		}
	}
	if r := try(recovery[0]); r.Status != 429 || r.Header.Get("Retry-After") == "" {
		t.Errorf("after five attempts even a right code waits: %d %s", r.Status, r.Raw)
	}
}

func TestAPasswordChangeEndsAStartedSignIn(t *testing.T) {
	a := newAPI(t)
	c, p, _, recovery := withTwoFactor(t, a)
	visitor := a.client(false)
	challenge := visitor.post("/api/v1/auth/login", map[string]string{"email": p.Email, "password": password}).data(t)["challenge"].(string)
	want(t, c.post("/api/v1/auth/password", map[string]string{"current_password": password, "new_password": "a-brand-new-password"}), 200, "")
	wantError(t, visitor.post("/api/v1/auth/login/2fa", map[string]string{"challenge": challenge, "code": recovery[0]}), 401,
		"this sign-in took too long - enter your password again")
}

func TestTurningTwoFactorOff(t *testing.T) {
	a := newAPI(t)
	c, p, _, recovery := withTwoFactor(t, a)
	off := func(password, code string) result {
		return c.post("/api/v1/auth/2fa/disable", map[string]string{"password": password, "code": code})
	}
	wantError(t, c.post("/api/v1/auth/2fa/setup", map[string]string{"password": password}), 409, "two-factor sign-in is already on")
	wantError(t, off("not-the-password", recovery[0]), 403, "the password is wrong")
	wantError(t, off(password, "AAAAAAAA-AAAAAAAA"), 403, "that code is wrong or was already used")
	if me := want(t, off(password, recovery[0]), 200, "One lock less").data(t); me["two_factor_enabled_at"] != nil {
		t.Errorf("me: %v", me)
	}
	a.client(false).login(t, p)

	var user models.User
	if err := db.DB.Take(&user, "email = ?", p.Email).Error; err != nil || user.TOTPSecret != nil {
		t.Errorf("the secret is removed: %v %v", user.TOTPSecret, err)
	}
	wantError(t, c.post("/api/v1/auth/2fa/enable", map[string]string{"code": "123456"}), 409, "start the two-factor setup first")
}

func TestTwoFactorSetupNeedsThePassword(t *testing.T) {
	a := newAPI(t)
	c, _ := a.newPlayer()
	wantError(t, c.post("/api/v1/auth/2fa/setup", map[string]string{"password": "wrong-password"}), 403, "the password is wrong")
	wantError(t, c.post("/api/v1/auth/2fa/disable", map[string]string{"password": password, "code": "123456"}), 409, "two-factor sign-in is not on")
	want(t, c.post("/api/v1/auth/2fa/setup", map[string]string{"password": password}), 200, "")
	wantError(t, c.post("/api/v1/auth/2fa/enable", map[string]string{"code": "000000"}), 403, "that code is wrong or was already used")
}

func TestTwoFactorDataNeverLeaves(t *testing.T) {
	a := newAPI(t)
	c, p, secret, _ := withTwoFactor(t, a)
	for _, path := range []string{"/api/v1/auth/me", "/api/v1/auth/account/export"} {
		if raw := c.get(path).Raw; strings.Contains(raw, secret) || strings.Contains(strings.ToLower(raw), "totp") {
			t.Errorf("%s leaks two-factor data: %s", path, raw)
		}
	}
	var user models.User
	if err := db.DB.Take(&user, "email = ?", p.Email).Error; err != nil {
		t.Fatal(err)
	}
	want(t, c.do("DELETE", "/api/v1/auth/account", map[string]string{"password": password}), 200, "")
	var left int64
	if err := db.DB.Model(&models.RecoveryCode{}).Where("user_id = ?", user.ID).Count(&left).Error; err != nil || left != 0 {
		t.Errorf("recovery codes after deletion: %d %v", left, err)
	}
}
