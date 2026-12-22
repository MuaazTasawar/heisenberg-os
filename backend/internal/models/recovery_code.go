package models

import "time"

// RecoveryCode signs a player in once when they lost their authenticator app. Only a hash is stored.
type RecoveryCode struct {
	ID       uint   `gorm:"primaryKey"`
	UserID   uint   `gorm:"not null;uniqueIndex:idx_recovery_codes_user_code"`
	CodeHash []byte `gorm:"not null;uniqueIndex:idx_recovery_codes_user_code"`
	UsedAt   *time.Time
}
