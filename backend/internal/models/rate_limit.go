package models

import "time"

// RateLimit is one client's request count in the current window (see package ratelimit).
type RateLimit struct {
	Key     string    `gorm:"primaryKey"`
	Count   int64     `gorm:"not null"`
	ResetAt time.Time `gorm:"not null;index"`
}
