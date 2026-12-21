package mail

import (
	"bufio"
	"context"
	"net"
	"net/mail"
	"strings"
	"testing"
	"time"

	"github.com/heisenberg-os/backend/internal/config"
)

// fakeServer speaks just enough SMTP to accept one message and hands back what it received.
func fakeServer(t *testing.T, offerStartTLS bool) (dial func(context.Context, string) (net.Conn, error), received chan string) {
	t.Helper()
	received = make(chan string, 1)
	dial = func(context.Context, string) (net.Conn, error) {
		client, server := net.Pipe()
		go func() {
			defer server.Close()
			r := bufio.NewReader(server)
			say := func(line string) { server.Write([]byte(line + "\r\n")) }
			say("220 fake ESMTP")
			var data strings.Builder
			for {
				line, err := r.ReadString('\n')
				if err != nil {
					return
				}
				cmd := strings.ToUpper(strings.TrimSpace(line))
				switch {
				case strings.HasPrefix(cmd, "EHLO"):
					if offerStartTLS {
						say("250-fake")
						say("250 STARTTLS")
					} else {
						say("250 fake")
					}
				case strings.HasPrefix(cmd, "MAIL FROM"), strings.HasPrefix(cmd, "RCPT TO"):
					data.WriteString(strings.TrimSpace(line) + "\n")
					say("250 ok")
				case cmd == "DATA":
					say("354 go ahead")
					for {
						l, err := r.ReadString('\n')
						if err != nil {
							return
						}
						if l == ".\r\n" {
							break
						}
						data.WriteString(l)
					}
					received <- data.String()
					say("250 queued")
				case cmd == "QUIT":
					say("221 bye")
					return
				default:
					say("502 not implemented")
				}
			}
		}()
		return client, nil
	}
	return dial, received
}

func sender(dial func(context.Context, string) (net.Conn, error), tlsMode string) *SMTP {
	s := New(config.SMTPConfig{Host: "mail.example.com", Port: 25, From: "Heisenberg OS <no-reply@example.com>", TLS: tlsMode})
	s.dial = dial
	return s
}

func TestAMessageIsDelivered(t *testing.T) {
	dial, received := fakeServer(t, false)
	err := sender(dial, "none").Send(context.Background(), Message{To: "walter@example.com", Subject: "Reset your password ✓", Text: "Line one\nLine two"})
	if err != nil {
		t.Fatal(err)
	}
	got := <-received
	for _, want := range []string{
		"MAIL FROM:<no-reply@example.com>",
		"RCPT TO:<walter@example.com>",
		`From: "Heisenberg OS" <no-reply@example.com>`,
		"To: <walter@example.com>",
		"Subject: =?utf-8?q?Reset_your_password_=E2=9C=93?=",
		"Content-Type: text/plain; charset=utf-8",
		"Line one\r\nLine two",
	} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %q in:\n%s", want, got)
		}
	}
}

func TestStartTLSIsRequiredWhenConfigured(t *testing.T) {
	dial, _ := fakeServer(t, false)
	err := sender(dial, "starttls").Send(context.Background(), Message{To: "walter@example.com", Subject: "x", Text: "x"})
	if err == nil || !strings.Contains(err.Error(), "does not offer STARTTLS") {
		t.Errorf("sending in the clear must be refused: %v", err)
	}
}

func TestHeaderInjectionIsRefused(t *testing.T) {
	dial, _ := fakeServer(t, false)
	for _, m := range []Message{
		{To: "walter@example.com\r\nBcc: everyone@example.com", Subject: "x"},
		{To: "walter@example.com", Subject: "x\r\nBcc: everyone@example.com"},
	} {
		if err := sender(dial, "none").Send(context.Background(), m); err == nil {
			t.Errorf("accepted %+v", m)
		}
	}
}

func TestComposeUsesCRLFAndAMessageID(t *testing.T) {
	from, _ := mail.ParseAddress("no-reply@example.com")
	to, _ := mail.ParseAddress("walter@example.com")
	out := string(Compose(from, to, Message{Subject: "s", Text: "a\nb"}, time.Date(2026, 12, 21, 9, 0, 0, 0, time.UTC)))
	if strings.Contains(strings.ReplaceAll(out, "\r\n", ""), "\n") {
		t.Error("every line must end in CRLF")
	}
	if !strings.Contains(out, "Date: Mon, 21 Dec 2026 09:00:00 +0000") || !strings.Contains(out, "@example.com>\r\n") {
		t.Errorf("headers: %s", out)
	}
}
