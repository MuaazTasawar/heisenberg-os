package auth

import (
	"context"
	"crypto/rand"
	"errors"
	"strings"
	"time"

	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/models"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

const (
	// ChallengeTTL is how long a player has to enter their code after the password.
	ChallengeTTL      = 5 * time.Minute
	recoveryCodeCount = 10
)

var (
	ErrWrongCode         = errors.New("that code is wrong or was already used")
	ErrChallengeInvalid  = errors.New("this sign-in took too long - enter your password again")
	ErrTwoFactorEnabled  = errors.New("two-factor sign-in is already on")
	ErrTwoFactorDisabled = errors.New("two-factor sign-in is not on")
	ErrTwoFactorNotSetUp = errors.New("start the two-factor setup first")
)

// newRecoveryCode returns 80 random bits as "XXXXXXXX-XXXXXXXX".
func newRecoveryCode() string {
	raw := make([]byte, 10)
	_, _ = rand.Read(raw)
	code := secretEncoding.EncodeToString(raw)
	return code[:8] + "-" + code[8:]
}

// cleanCode undoes what people do to codes when typing them: spaces, dashes, lower case.
func cleanCode(code string) string {
	return strings.ToUpper(strings.NewReplacer(" ", "", "-", "").Replace(code))
}

// StartTwoFactor stores a new secret for the player and returns it. Nothing changes for sign-in
// until EnableTwoFactor proves that the player's app has it.
func StartTwoFactor(ctx context.Context, key string, userID uint, password string) (secret, uri string, err error) {
	user, err := checkPassword(userID, password)
	if err != nil {
		return "", "", err
	}
	raw := newTOTPSecret()
	sealed, err := sealSecret(key, userID, raw)
	if err != nil {
		return "", "", err
	}
	res := db.DB.WithContext(ctx).Model(&models.User{}).
		Where("id = ? AND two_factor_enabled_at IS NULL", userID).
		Updates(map[string]any{"totp_secret": sealed, "totp_last_step": 0})
	if res.Error != nil {
		return "", "", res.Error
	}
	if res.RowsAffected == 0 {
		return "", "", ErrTwoFactorEnabled
	}
	return secretEncoding.EncodeToString(raw), otpauthURL(raw, user.Email), nil
}

// lockUser loads the player and holds their row until the transaction ends.
func lockUser(tx *gorm.DB, userID uint) (*models.User, error) {
	var user models.User
	err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Take(&user, userID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, ErrUserNotFound
	}
	if err != nil {
		return nil, err
	}
	return &user, nil
}

// EnableTwoFactor turns two-factor sign-in on after checking a code from the player's app, and
// returns the recovery codes. They are stored hashed, so this is the only time they can be shown.
func EnableTwoFactor(ctx context.Context, key string, userID uint, code string, now time.Time) ([]string, error) {
	codes := make([]string, recoveryCodeCount)
	err := db.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		user, err := lockUser(tx, userID)
		if err != nil {
			return err
		}
		if user.TwoFactorEnabledAt != nil {
			return ErrTwoFactorEnabled
		}
		if len(user.TOTPSecret) == 0 {
			return ErrTwoFactorNotSetUp
		}
		secret, err := openSecret(key, userID, user.TOTPSecret)
		if err != nil {
			return err
		}
		step := matchTOTP(secret, cleanCode(code), user.TOTPLastStep, now)
		if step == 0 {
			return ErrWrongCode
		}
		if err := tx.Model(&models.User{}).Where("id = ?", userID).
			Updates(map[string]any{"two_factor_enabled_at": now, "totp_last_step": step}).Error; err != nil {
			return err
		}
		if err := tx.Where("user_id = ?", userID).Delete(&models.RecoveryCode{}).Error; err != nil {
			return err
		}
		rows := make([]models.RecoveryCode, recoveryCodeCount)
		for i := range rows {
			codes[i] = newRecoveryCode()
			rows[i] = models.RecoveryCode{UserID: userID, CodeHash: hashToken(cleanCode(codes[i]))}
		}
		return tx.Create(&rows).Error
	})
	if err != nil {
		return nil, err
	}
	return codes, nil
}

// useCode accepts a code from the player's app or one of their recovery codes. Either works once.
func useCode(tx *gorm.DB, key string, user *models.User, code string, now time.Time) error {
	code = cleanCode(code)
	if len(code) != totpDigits {
		res := tx.Model(&models.RecoveryCode{}).
			Where("user_id = ? AND code_hash = ? AND used_at IS NULL", user.ID, hashToken(code)).Update("used_at", now)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return ErrWrongCode
		}
		return nil
	}
	secret, err := openSecret(key, user.ID, user.TOTPSecret)
	if err != nil {
		return err
	}
	step := matchTOTP(secret, code, user.TOTPLastStep, now)
	if step == 0 {
		return ErrWrongCode
	}
	return tx.Model(&models.User{}).Where("id = ?", user.ID).Update("totp_last_step", step).Error
}

// FinishLogin is the second step of signing in: version is the one the password was checked for.
func FinishLogin(ctx context.Context, key string, userID uint, version int, code string, now time.Time) (*models.User, error) {
	var user *models.User
	err := db.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		user, err = lockUser(tx, userID)
		if errors.Is(err, ErrUserNotFound) {
			return ErrChallengeInvalid
		}
		if err != nil {
			return err
		}
		// The password changed, or two-factor was turned off, since the first step.
		if user.TokenVersion != version || user.TwoFactorEnabledAt == nil {
			return ErrChallengeInvalid
		}
		return useCode(tx, key, user, code, now)
	})
	if err != nil {
		return nil, err
	}
	return user, nil
}

// DisableTwoFactor turns two-factor sign-in off. It takes the password and a code, so neither a
// stolen session nor a stolen password is enough.
func DisableTwoFactor(ctx context.Context, key string, userID uint, password, code string, now time.Time) (*models.User, error) {
	if _, err := checkPassword(userID, password); err != nil {
		return nil, err
	}
	err := db.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		user, err := lockUser(tx, userID)
		if err != nil {
			return err
		}
		if user.TwoFactorEnabledAt == nil {
			return ErrTwoFactorDisabled
		}
		if err := useCode(tx, key, user, code, now); err != nil {
			return err
		}
		if err := tx.Where("user_id = ?", userID).Delete(&models.RecoveryCode{}).Error; err != nil {
			return err
		}
		return tx.Model(&models.User{}).Where("id = ?", userID).
			Updates(map[string]any{"two_factor_enabled_at": nil, "totp_secret": nil, "totp_last_step": 0}).Error
	})
	if err != nil {
		return nil, err
	}
	return GetUser(userID)
}

func recoveryCodesLeft(ctx context.Context, userID uint) (int, error) {
	var left int64
	err := db.DB.WithContext(ctx).Model(&models.RecoveryCode{}).Where("user_id = ? AND used_at IS NULL", userID).Count(&left).Error
	return int(left), err
}
