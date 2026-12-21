package game

import (
	"context"
	"testing"

	"github.com/heisenberg-os/backend/internal/db"
	"github.com/heisenberg-os/backend/internal/models"
)

func alias(t *testing.T, userID uint, name string, hidden bool) {
	t.Helper()
	if err := db.DB.Model(&models.User{}).Where("id = ?", userID).
		Updates(map[string]any{"alias": name, "leaderboard_hidden": hidden}).Error; err != nil {
		t.Fatal(err)
	}
}

func TestTheLeaderboardRanksByTerritoriesThenCleanMoney(t *testing.T) {
	openTestDB(t)
	// territory 10 and above beats everything other tests create
	tag := unique("lb")
	gus, walt, jesse, hidden := newUser(t), newUser(t), newUser(t), newUser(t)
	setEmpire(t, gus, map[string]any{"territory_count": 10, "clean_money": 1000.0})
	setEmpire(t, walt, map[string]any{"territory_count": 10, "clean_money": 5000.0})
	setEmpire(t, jesse, map[string]any{"territory_count": 10, "clean_money": 5000.0}) // a tie: the older empire wins
	setEmpire(t, hidden, map[string]any{"territory_count": 10, "clean_money": 9e9})
	alias(t, gus, tag+"gus", false)
	alias(t, walt, tag+"walt", false)
	alias(t, jesse, tag+"jesse", false)
	alias(t, hidden, tag+"hidden", true)

	board, err := computeLeaderboard()
	if err != nil {
		t.Fatal(err)
	}
	var mine []LeaderboardEntry
	for _, e := range board.Entries {
		if len(e.Alias) > len(tag) && e.Alias[:len(tag)] == tag {
			mine = append(mine, e)
		}
	}
	if len(mine) != 3 || mine[0].Alias != tag+"walt" || mine[1].Alias != tag+"jesse" || mine[2].Alias != tag+"gus" {
		t.Fatalf("order: %+v", mine)
	}
	if !mine[0].Kingpin || mine[0].Rank >= mine[1].Rank || mine[1].Rank >= mine[2].Rank {
		t.Errorf("ranks and kingpins: %+v", mine)
	}

	for userID, want := range map[uint]int64{walt: int64(mine[0].Rank), jesse: int64(mine[1].Rank), gus: int64(mine[2].Rank)} {
		s, err := GetStanding(context.Background(), userID)
		if err != nil || s.Rank == nil || *s.Rank != want || s.Players != board.Players {
			t.Errorf("standing of %d: %+v %v, want rank %d", userID, s, err, want)
		}
	}
	if s, _ := GetStanding(context.Background(), hidden); s.Rank != nil || !s.Hidden {
		t.Errorf("a hidden player has no rank: %+v", s)
	}
	fresh := newUser(t)
	if s, err := GetStanding(context.Background(), fresh); err != nil || s.Rank == nil || *s.Rank < 1 {
		t.Errorf("a player who never played gets an empire and a rank: %+v %v", s, err)
	}
}
