package auth

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/hkdf"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha1" // RFC 6238's default, and the only algorithm every authenticator app supports
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base32"
	"encoding/binary"
	"errors"
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"time"
)

const (
	totpPeriod = 30 // seconds
	totpDigits = 6
	// totpSkew accepts the previous and the next code too, for phones whose clock is a little off.
	totpSkew = 1
)

var secretEncoding = base32.StdEncoding.WithPadding(base32.NoPadding)

func newTOTPSecret() []byte {
	secret := make([]byte, 20)
	_, _ = rand.Read(secret)
	return secret
}

// totpCode is the code for one 30-second step (RFC 6238 with SHA-1 and 6 digits).
func totpCode(secret []byte, step int64) string {
	mac := hmac.New(sha1.New, secret)
	_ = binary.Write(mac, binary.BigEndian, step)
	sum := mac.Sum(nil)
	offset := sum[len(sum)-1] & 0x0f
	value := binary.BigEndian.Uint32(sum[offset:offset+4]) & 0x7fffffff
	return fmt.Sprintf("%0*d", totpDigits, value%1_000_000)
}

// matchTOTP returns the step the code belongs to, or 0 when it is wrong or its step is not after
// lastStep (a code works once).
func matchTOTP(secret []byte, code string, lastStep int64, now time.Time) int64 {
	current := now.Unix() / totpPeriod
	var matched int64
	for step := current - totpSkew; step <= current+totpSkew; step++ {
		if subtle.ConstantTimeCompare([]byte(totpCode(secret, step)), []byte(code)) == 1 && step > lastStep {
			matched = step
		}
	}
	return matched
}

// otpauthURL is what authenticator apps read from the QR code.
func otpauthURL(secret []byte, account string) string {
	const issuer = "Heisenberg OS"
	q := url.Values{
		"secret": {secretEncoding.EncodeToString(secret)},
		"issuer": {issuer},
		"digits": {strconv.Itoa(totpDigits)},
		"period": {strconv.Itoa(totpPeriod)},
	}
	// Some apps show "+" literally, so spaces are written as %20.
	return "otpauth://totp/" + url.PathEscape(issuer+":"+account) + "?" + strings.ReplaceAll(q.Encode(), "+", "%20")
}

func secretCipher(key string) (cipher.AEAD, error) {
	derived, err := hkdf.Key(sha256.New, []byte(key), nil, "heisenberg-os two-factor secrets v1", 32)
	if err != nil {
		return nil, err
	}
	block, err := aes.NewCipher(derived)
	if err != nil {
		return nil, err
	}
	return cipher.NewGCM(block)
}

// sealSecret encrypts a secret for storage. It is bound to the player, so a stored value copied to
// another row does not decrypt.
func sealSecret(key string, userID uint, secret []byte) ([]byte, error) {
	aead, err := secretCipher(key)
	if err != nil {
		return nil, err
	}
	nonce := make([]byte, aead.NonceSize())
	_, _ = rand.Read(nonce)
	return aead.Seal(nonce, nonce, secret, []byte(strconv.FormatUint(uint64(userID), 10))), nil
}

func openSecret(key string, userID uint, sealed []byte) ([]byte, error) {
	aead, err := secretCipher(key)
	if err != nil {
		return nil, err
	}
	if len(sealed) < aead.NonceSize() {
		return nil, errors.New("stored two-factor secret is damaged")
	}
	nonce, data := sealed[:aead.NonceSize()], sealed[aead.NonceSize():]
	secret, err := aead.Open(nil, nonce, data, []byte(strconv.FormatUint(uint64(userID), 10)))
	if err != nil {
		return nil, errors.New("stored two-factor secret does not decrypt: was TWO_FACTOR_KEY or JWT_SECRET changed?")
	}
	return secret, nil
}
