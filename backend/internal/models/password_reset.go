package models

import "time"

// PasswordReset is one emailed reset link. Only a hash of the link's token is stored, so a leak of
// this table cannot be used to take over accounts.
type PasswordReset struct {
	ID        uint      `gorm:"primaryKey"`
	UserID    uint      `gorm:"not null;index:idx_password_resets_user"`
	TokenHash []byte    `gorm:"not null;uniqueIndex"`
	CreatedAt time.Time `gorm:"not null"`
	ExpiresAt time.Time `gorm:"not null"`
	UsedAt    *time.Time
}
