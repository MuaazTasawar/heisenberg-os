package game

import (
	"context"
	"errors"
	"time"

	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/empire"
	"github.com/heisenberg-os/backend/internal/models"
	"gorm.io/gorm"
)

// LeaderboardSize is how many empires the public leaderboard shows.
const LeaderboardSize = 25

// LeaderboardEntry is one public line of the leaderboard: the alias and the empire's standing,
// nothing that identifies the account.
type LeaderboardEntry struct {
	Rank        int     `json:"rank"`
	Alias       string  `json:"alias"`
	Empire      string  `json:"empire"`
	Territories int     `json:"territories"`
	CleanMoney  float64 `json:"clean_money"`
	// Kingpin: every territory there is to claim.
	Kingpin bool `json:"kingpin"`
}

type Leaderboard struct {
	Entries []LeaderboardEntry `json:"entries"`
	// Players counts every empire that takes part (hidden ones do not).
	Players      int64 `json:"players"`
	MaxTerritory int   `json:"max_territories"`
}

// The order everywhere: territories, then clean money, then the older empire first.
const rankingOrder = "empires.territory_count DESC, empires.clean_money DESC, empires.id ASC"

func visibleEmpires(g *gorm.DB) *gorm.DB {
	return g.Model(&models.Empire{}).
		Joins("JOIN users ON users.id = empires.user_id AND users.deleted_at IS NULL").
		Where("users.leaderboard_hidden = ?", false)
}

func computeLeaderboard() (*Leaderboard, error) {
	var rows []struct {
		Alias          string
		Name           string
		TerritoryCount int
		CleanMoney     float64
	}
	g := db.DB
	if err := visibleEmpires(g).Select("users.alias, empires.name, empires.territory_count, empires.clean_money").
		Order(rankingOrder).Limit(LeaderboardSize).Scan(&rows).Error; err != nil {
		return nil, err
	}
	out := &Leaderboard{Entries: make([]LeaderboardEntry, 0, len(rows)), MaxTerritory: empire.MaxTerritories}
	if err := visibleEmpires(g).Count(&out.Players).Error; err != nil {
		return nil, err
	}
	for i, r := range rows {
		out.Entries = append(out.Entries, LeaderboardEntry{
			Rank: i + 1, Alias: r.Alias, Empire: r.Name, Territories: r.TerritoryCount,
			CleanMoney: round2(r.CleanMoney), Kingpin: r.TerritoryCount >= empire.MaxTerritories,
		})
	}
	return out, nil
}

var defaultLeaderboard = newCache(time.Now, statsTTL, computeLeaderboard)

// GetLeaderboard returns the public leaderboard, at most statsTTL old.
func GetLeaderboard() (Leaderboard, error) { return defaultLeaderboard.get() }

// Standing is where one player stands.
type Standing struct {
	// Rank is nil while the player is hidden from the leaderboard.
	Rank    *int64 `json:"rank"`
	Players int64  `json:"players"`
	Hidden  bool   `json:"hidden"`
}

// GetStanding computes the player's own rank, always fresh.
func GetStanding(ctx context.Context, userID uint) (*Standing, error) {
	// Every player has an empire from their first look at the game on; make sure this one does.
	if _, err := empire.Get(userID); err != nil {
		return nil, err
	}
	g := db.DB.WithContext(ctx)
	var me struct {
		ID                uint
		TerritoryCount    int
		CleanMoney        float64
		LeaderboardHidden bool
	}
	err := g.Model(&models.Empire{}).Joins("JOIN users ON users.id = empires.user_id").
		Where("empires.user_id = ?", userID).
		Select("empires.id, empires.territory_count, empires.clean_money, users.leaderboard_hidden").Take(&me).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return &Standing{}, nil
	}
	if err != nil {
		return nil, err
	}
	out := &Standing{Hidden: me.LeaderboardHidden}
	if err := visibleEmpires(g).Count(&out.Players).Error; err != nil {
		return nil, err
	}
	if me.LeaderboardHidden {
		return out, nil
	}
	var ahead int64
	if err := visibleEmpires(g).Where(`empires.territory_count > ?
		OR (empires.territory_count = ? AND empires.clean_money > ?)
		OR (empires.territory_count = ? AND empires.clean_money = ? AND empires.id < ?)`,
		me.TerritoryCount, me.TerritoryCount, me.CleanMoney, me.TerritoryCount, me.CleanMoney, me.ID).
		Count(&ahead).Error; err != nil {
		return nil, err
	}
	rank := ahead + 1
	out.Rank = &rank
	return out, nil
}
