package auth

import (
	"bytes"
	"net/url"
	"strings"
	"testing"
	"time"
)

// The SHA-1 vectors of RFC 6238, appendix B, cut to six digits.
func TestTOTPMatchesTheStandard(t *testing.T) {
	secret := []byte("12345678901234567890")
	for unix, want := range map[int64]string{
		59: "287082", 1111111109: "081804", 1111111111: "050471",
		1234567890: "005924", 2000000000: "279037", 20000000000: "353130",
	} {
		if got := totpCode(secret, unix/totpPeriod); got != want {
			t.Errorf("at %d: %s, want %s", unix, got, want)
		}
	}
}

func TestACodeWorksOnceAndOnlyAroundItsTime(t *testing.T) {
	secret, now := newTOTPSecret(), time.Unix(1_800_000_000, 0)
	step := now.Unix() / totpPeriod
	for _, tc := range []struct {
		name     string
		codeStep int64
		lastStep int64
		want     int64
	}{
		{"now", step, 0, step},
		{"a slow phone", step - 1, 0, step - 1},
		{"a fast phone", step + 1, 0, step + 1},
		{"too old", step - 2, 0, 0},
		{"too new", step + 2, 0, 0},
		{"used before", step, step, 0},
		{"older than one used before", step - 1, step, 0},
	} {
		if got := matchTOTP(secret, totpCode(secret, tc.codeStep), tc.lastStep, now); got != tc.want {
			t.Errorf("%s: step %d, want %d", tc.name, got, tc.want)
		}
	}
	if matchTOTP(secret, "", 0, now) != 0 || matchTOTP(secret, "12345", 0, now) != 0 {
		t.Error("short codes never match")
	}
}

func TestSecretsAreEncryptedForOnePlayer(t *testing.T) {
	secret := newTOTPSecret()
	sealed, err := sealSecret("key one", 7, secret)
	if err != nil || bytes.Contains(sealed, secret) {
		t.Fatalf("the secret is readable: %v", err)
	}
	if got, err := openSecret("key one", 7, sealed); err != nil || !bytes.Equal(got, secret) {
		t.Errorf("round trip: %v", err)
	}
	for name, open := range map[string]func() ([]byte, error){
		"another key":    func() ([]byte, error) { return openSecret("key two", 7, sealed) },
		"another player": func() ([]byte, error) { return openSecret("key one", 8, sealed) },
		"cut off":        func() ([]byte, error) { return openSecret("key one", 7, sealed[:5]) },
	} {
		if _, err := open(); err == nil {
			t.Errorf("%s must not decrypt", name)
		}
	}
}

func TestTheQRCodeAddress(t *testing.T) {
	raw := otpauthURL([]byte("12345678901234567890"), "walt+lab@example.com")
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "otpauth" || u.Host != "totp" || u.Path != "/Heisenberg OS:walt+lab@example.com" {
		t.Fatalf("%s: %v", raw, err)
	}
	if q := u.Query(); q.Get("secret") != "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ" || q.Get("issuer") != "Heisenberg OS" || strings.Contains(u.RawQuery, "+") {
		t.Errorf("query: %s", u.RawQuery)
	}
}

func TestActionTokensOnlyWorkForTheirPurpose(t *testing.T) {
	secret, now := []byte(strings.Repeat("k", 32)), time.Now()
	challenge, err := issueAction(secret, purposeTwoFactor, actionClaims{UserID: 3, Version: 2}, time.Minute, now)
	if err != nil {
		t.Fatal(err)
	}
	if claims, err := parseAction(secret, purposeTwoFactor, challenge, now); err != nil || claims.UserID != 3 || claims.Version != 2 {
		t.Errorf("%+v %v", claims, err)
	}
	if _, err := ParseToken(secret, challenge); err == nil {
		t.Error("a challenge must not work as a session")
	}
	if _, err := parseAction(secret, purposeVerifyEmail, challenge, now); err == nil {
		t.Error("a challenge must not verify an email")
	}
	if _, err := parseAction(secret, purposeTwoFactor, challenge, now.Add(2*time.Minute)); err == nil {
		t.Error("it expires")
	}
	session, _ := IssueToken(secret, 3, 2, time.Hour, now)
	if _, err := parseAction(secret, purposeTwoFactor, session, now); err == nil {
		t.Error("a session is not a challenge")
	}
}
