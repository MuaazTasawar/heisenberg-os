package auth

import (
	"context"
	"errors"

	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/models"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

var (
	ErrSessionRevoked = errors.New("this session has ended")
	ErrWrongPassword  = errors.New("the current password is wrong")
	ErrSamePassword   = errors.New("the new password must be different from the current one")
	ErrAccountChanged = errors.New("the account was just changed somewhere else - try again")
)

// CheckSession makes sure the account behind a valid token still exists and that the token was
// not revoked since it was issued. It costs one primary-key lookup per request.
func CheckSession(ctx context.Context, userID uint, version int) error {
	var user models.User
	err := db.DB.WithContext(ctx).Select("id", "token_version").Take(&user, userID).Error
	switch {
	case errors.Is(err, gorm.ErrRecordNotFound):
		return ErrUserNotFound
	case err != nil:
		return err
	case user.TokenVersion != version:
		return ErrSessionRevoked
	}
	return nil
}

// RevokeSessions signs the player out everywhere: every token issued so far stops working.
func RevokeSessions(userID uint) error {
	res := db.DB.Model(&models.User{}).Where("id = ?", userID).
		Update("token_version", gorm.Expr("token_version + 1"))
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return ErrUserNotFound
	}
	return nil
}

// ChangePassword replaces the password after checking the current one, and revokes every token
// issued so far. The returned user carries the new token version.
func ChangePassword(userID uint, current, next string) (*models.User, error) {
	user, err := GetUser(userID)
	if err != nil {
		return nil, err
	}
	if bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(current)) != nil {
		return nil, ErrWrongPassword
	}
	if current == next {
		return nil, ErrSamePassword
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(next), bcryptCost)
	if err != nil {
		return nil, err
	}
	// Only if nobody changed the account in the meantime: two simultaneous changes cannot both win.
	res := db.DB.Model(&models.User{}).
		Where("id = ? AND token_version = ?", user.ID, user.TokenVersion).
		Updates(map[string]any{"password_hash": string(hash), "token_version": user.TokenVersion + 1})
	if res.Error != nil {
		return nil, res.Error
	}
	if res.RowsAffected == 0 {
		return nil, ErrAccountChanged
	}
	user.PasswordHash = string(hash)
	user.TokenVersion++
	return user, nil
}
