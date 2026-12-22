package auth

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"strings"
	"time"

	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/models"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

const (
	// ResetTTL is how long an emailed reset link works.
	ResetTTL = 30 * time.Minute
	// resetCooldown stops one address from being flooded with reset emails.
	resetCooldown = time.Minute
)

var ErrResetInvalid = errors.New("this reset link is invalid, expired or already used - ask for a new one")

func hashToken(token string) []byte {
	sum := sha256.Sum256([]byte(token))
	return sum[:]
}

// RequestPasswordReset creates a reset token for the account with this email. It returns an empty
// token, and no error, when there is no such account or a link was sent less than a minute ago:
// the caller answers the same way in every case, so the answer never reveals whether an email is
// registered.
func RequestPasswordReset(ctx context.Context, email string, now time.Time) (string, *models.User, error) {
	email = strings.ToLower(strings.TrimSpace(email))
	var user models.User
	err := db.DB.WithContext(ctx).Where("email = ?", email).Take(&user).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return "", nil, nil
	}
	if err != nil {
		return "", nil, err
	}

	var raw [32]byte
	_, _ = rand.Read(raw[:])
	token := base64.RawURLEncoding.EncodeToString(raw[:])

	created := false
	err = db.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		// One request at a time per player: lock the user row.
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Select("id").Take(&models.User{}, user.ID).Error; err != nil {
			return err
		}
		var recent int64
		if err := tx.Model(&models.PasswordReset{}).
			Where("user_id = ? AND created_at > ?", user.ID, now.Add(-resetCooldown)).Count(&recent).Error; err != nil {
			return err
		}
		if recent > 0 {
			return nil
		}
		// Only the newest link works: older ones are retired, and long-dead ones are removed.
		if err := tx.Where("user_id = ? AND expires_at < ?", user.ID, now.Add(-24*time.Hour)).Delete(&models.PasswordReset{}).Error; err != nil {
			return err
		}
		if err := tx.Model(&models.PasswordReset{}).Where("user_id = ? AND used_at IS NULL", user.ID).Update("used_at", now).Error; err != nil {
			return err
		}
		created = true
		return tx.Create(&models.PasswordReset{UserID: user.ID, TokenHash: hashToken(token), CreatedAt: now, ExpiresAt: now.Add(ResetTTL)}).Error
	})
	if err != nil || !created {
		return "", nil, err
	}
	return token, &user, nil
}

// ResetPassword sets a new password with a token from RequestPasswordReset. The token works once,
// and every session of the player ends.
func ResetPassword(ctx context.Context, token, password string, now time.Time) error {
	if len(token) < 20 || len(token) > 100 {
		return ErrResetInvalid
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcryptCost)
	if err != nil {
		return err
	}
	return db.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var reset models.PasswordReset
		err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("token_hash = ? AND used_at IS NULL AND expires_at > ?", hashToken(token), now).Take(&reset).Error
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return ErrResetInvalid
		}
		if err != nil {
			return err
		}
		if err := tx.Model(&models.PasswordReset{}).Where("user_id = ? AND used_at IS NULL", reset.UserID).Update("used_at", now).Error; err != nil {
			return err
		}
		res := tx.Model(&models.User{}).Where("id = ?", reset.UserID).
			Updates(map[string]any{
				"password_hash": string(hash),
				"token_version": gorm.Expr("token_version + 1"),
				// Only someone who reads this mailbox has the link.
				"email_verified_at": gorm.Expr("COALESCE(email_verified_at, ?)", now),
			})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return ErrResetInvalid
		}
		return nil
	})
}

// checkPassword loads the player and verifies their password.
func checkPassword(userID uint, password string) (*models.User, error) {
	user, err := GetUser(userID)
	if err != nil {
		return nil, err
	}
	if bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(password)) != nil {
		return nil, ErrWrongPassword
	}
	return user, nil
}

// DeleteAccount removes the player and everything of theirs for good, after checking the password.
func DeleteAccount(ctx context.Context, userID uint, password string) error {
	if _, err := checkPassword(userID, password); err != nil {
		return err
	}
	return db.DB.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var empireIDs []uint
		if err := tx.Unscoped().Model(&models.Empire{}).Where("user_id = ?", userID).Pluck("id", &empireIDs).Error; err != nil {
			return err
		}
		if len(empireIDs) > 0 {
			for _, model := range []any{&models.Transaction{}, &models.LegalCase{}, &models.DEAThreat{}, &models.FrontBusiness{}} {
				if err := tx.Unscoped().Where("empire_id IN ?", empireIDs).Delete(model).Error; err != nil {
					return err
				}
			}
			if err := tx.Unscoped().Where("id IN ?", empireIDs).Delete(&models.Empire{}).Error; err != nil {
				return err
			}
		}
		for _, model := range []any{&models.PasswordReset{}, &models.RecoveryCode{}} {
			if err := tx.Where("user_id = ?", userID).Delete(model).Error; err != nil {
				return err
			}
		}
		res := tx.Unscoped().Delete(&models.User{}, userID)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return ErrUserNotFound
		}
		return nil
	})
}

// Export is everything the game stores about one player (GDPR art. 15 and 20).
type Export struct {
	ExportedAt   time.Time              `json:"exported_at"`
	Account      ExportAccount          `json:"account"`
	Empire       *models.Empire         `json:"empire"`
	Transactions []models.Transaction   `json:"transactions"`
	LegalCases   []models.LegalCase     `json:"legal_cases"`
	DEAThreats   []models.DEAThreat     `json:"dea_threats"`
	Fronts       []models.FrontBusiness `json:"front_businesses"`
}

type ExportAccount struct {
	ID                 uint       `json:"id"`
	Username           string     `json:"username"`
	Email              string     `json:"email"`
	EmailVerifiedAt    *time.Time `json:"email_verified_at"`
	Alias              string     `json:"alias"`
	LeaderboardHidden  bool       `json:"leaderboard_hidden"`
	TwoFactorEnabledAt *time.Time `json:"two_factor_enabled_at"`
	CreatedAt          time.Time  `json:"created_at"`
}

// ExportAccountData collects the player's data. Secrets (the password hash, the two-factor
// secret and the recovery codes) are left out.
func ExportAccountData(ctx context.Context, userID uint, now time.Time) (*Export, error) {
	user, err := GetUser(userID)
	if err != nil {
		return nil, err
	}
	out := &Export{
		ExportedAt: now.UTC(),
		Account: ExportAccount{ID: user.ID, Username: user.Username, Email: user.Email, Alias: user.Alias,
			LeaderboardHidden: user.LeaderboardHidden, CreatedAt: user.CreatedAt,
			EmailVerifiedAt: user.EmailVerifiedAt, TwoFactorEnabledAt: user.TwoFactorEnabledAt},
		Transactions: []models.Transaction{}, LegalCases: []models.LegalCase{}, DEAThreats: []models.DEAThreat{},
		Fronts: []models.FrontBusiness{},
	}
	g := db.DB.WithContext(ctx)
	var emp models.Empire
	err = g.Where("user_id = ?", userID).Take(&emp).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return out, nil
	}
	if err != nil {
		return nil, err
	}
	out.Empire = &emp
	for _, q := range []struct {
		dst any
	}{{&out.Transactions}, {&out.LegalCases}, {&out.DEAThreats}, {&out.Fronts}} {
		if err := g.Where("empire_id = ?", emp.ID).Order("id").Find(q.dst).Error; err != nil {
			return nil, err
		}
	}
	return out, nil
}

// SetLeaderboardHidden changes whether the player appears on the public leaderboard.
func SetLeaderboardHidden(ctx context.Context, userID uint, hidden bool) (*models.User, error) {
	res := db.DB.WithContext(ctx).Model(&models.User{}).Where("id = ?", userID).Update("leaderboard_hidden", hidden)
	if res.Error != nil {
		return nil, res.Error
	}
	if res.RowsAffected == 0 {
		return nil, ErrUserNotFound
	}
	return GetUser(userID)
}
