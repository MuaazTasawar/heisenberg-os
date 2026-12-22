package models

import "time"

type User struct {
	Base
	Username     string `gorm:"uniqueIndex;not null" json:"username"`
	Email        string `gorm:"uniqueIndex;not null" json:"email"`
	PasswordHash string `gorm:"not null" json:"-"`
	Alias        string `json:"alias"`
	// TokenVersion is copied into every token. Raising it signs the player out everywhere.
	TokenVersion int `gorm:"not null;default:0" json:"-"`
	// LeaderboardHidden keeps the player's empire off the public leaderboard.
	LeaderboardHidden bool       `gorm:"not null;default:false" json:"leaderboard_hidden"`
	EmailVerifiedAt   *time.Time `json:"email_verified_at"`
	// TOTPSecret is encrypted. Without TwoFactorEnabledAt it belongs to an unfinished setup.
	TOTPSecret         []byte     `gorm:"column:totp_secret" json:"-"`
	TwoFactorEnabledAt *time.Time `json:"two_factor_enabled_at"`
	TOTPLastStep       int64      `gorm:"column:totp_last_step;not null;default:0" json:"-"`
	Empire             *Empire    `json:"empire,omitempty"`

	// EmailUnverified asks clients to show the "verify your email" notice. It stays false on
	// servers that cannot send email.
	EmailUnverified bool `gorm:"-" json:"email_unverified"`
	// RecoveryCodesLeft is filled in for players with two-factor sign-in.
	RecoveryCodesLeft int `gorm:"-" json:"recovery_codes_left"`
}
