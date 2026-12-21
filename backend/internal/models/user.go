package models

type User struct {
	Base
	Username     string `gorm:"uniqueIndex;not null" json:"username"`
	Email        string `gorm:"uniqueIndex;not null" json:"email"`
	PasswordHash string `gorm:"not null" json:"-"`
	Alias        string `json:"alias"`
	// TokenVersion is copied into every token. Raising it signs the player out everywhere.
	TokenVersion int `gorm:"not null;default:0" json:"-"`
	// LeaderboardHidden keeps the player's empire off the public leaderboard.
	LeaderboardHidden bool    `gorm:"not null;default:false" json:"leaderboard_hidden"`
	Empire            *Empire `json:"empire,omitempty"`
}
