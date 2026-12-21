package db

import (
	"crypto/sha256"
	"embed"
	"encoding/hex"
	"fmt"
	"io/fs"
	"log/slog"
	"regexp"
	"sort"
	"strconv"
	"time"

	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// Migrations are plain SQL files named NNNN_description.sql. Each one runs once, in order, and is
// recorded in schema_migrations together with a checksum of its text.
//
// Rules for writing one: never edit a file that was released (add a new one instead), keep each
// file small enough to run inside one transaction, and do not use CREATE INDEX CONCURRENTLY
// (it cannot run inside a transaction).
//
//go:embed migrations/*.sql
var migrationFiles embed.FS

var migrationName = regexp.MustCompile(`^(\d{4})_([a-z0-9_]+)\.sql$`)

// migrationLockKey is the Postgres advisory lock that keeps two servers starting at the same time
// from migrating at once. The value is arbitrary but must never change.
const migrationLockKey = 7_461_947_000_001

type Migration struct {
	Version  int
	Name     string
	SQL      string
	Checksum string
}

// AppliedMigration is a row of schema_migrations.
type AppliedMigration struct {
	Version   int       `gorm:"primaryKey"`
	Name      string    `gorm:"not null"`
	Checksum  string    `gorm:"not null"`
	AppliedAt time.Time `gorm:"not null"`
}

func (AppliedMigration) TableName() string { return "schema_migrations" }

// Migrations returns every embedded migration in order.
func Migrations() ([]Migration, error) { return loadMigrations(migrationFiles, "migrations") }

func loadMigrations(fsys fs.FS, dir string) ([]Migration, error) {
	entries, err := fs.ReadDir(fsys, dir)
	if err != nil {
		return nil, err
	}
	var out []Migration
	seen := map[int]string{}
	for _, entry := range entries {
		m := migrationName.FindStringSubmatch(entry.Name())
		if m == nil {
			return nil, fmt.Errorf("migration file %q must be named like 0001_description.sql", entry.Name())
		}
		version, _ := strconv.Atoi(m[1])
		if other, dup := seen[version]; dup {
			return nil, fmt.Errorf("migrations %q and %q share version %d", other, entry.Name(), version)
		}
		seen[version] = entry.Name()
		body, err := fs.ReadFile(fsys, dir+"/"+entry.Name())
		if err != nil {
			return nil, err
		}
		sum := sha256.Sum256(body)
		out = append(out, Migration{Version: version, Name: m[2], SQL: string(body), Checksum: hex.EncodeToString(sum[:])})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Version < out[j].Version })
	for i, m := range out {
		if m.Version != i+1 {
			return nil, fmt.Errorf("migration versions must run 1, 2, 3 ... without gaps: %04d is missing", i+1)
		}
	}
	return out, nil
}

// Migrate brings the schema up to date. Everything pending runs in one transaction while holding
// an advisory lock: either the whole upgrade is applied or none of it, and a second server that
// starts meanwhile waits and then finds nothing to do. A database whose applied migrations do not
// match the files (an edited migration, or a newer server's schema) is refused.
func Migrate(g *gorm.DB) error {
	migrations, err := Migrations()
	if err != nil {
		return err
	}
	return migrate(g, migrations)
}

func migrate(g *gorm.DB, migrations []Migration) error {
	// Migrations are slow by nature; the slow-query log would print every one of them in full.
	// Errors still reach the log, and each applied migration is logged below.
	g = g.Session(&gorm.Session{Logger: g.Logger.LogMode(logger.Error)})
	err := g.Transaction(func(tx *gorm.DB) error {
		if err := tx.Exec("SELECT pg_advisory_xact_lock(?)", migrationLockKey).Error; err != nil {
			return err
		}
		if err := tx.Exec(`CREATE TABLE IF NOT EXISTS schema_migrations (
			version    bigint PRIMARY KEY,
			name       text NOT NULL,
			checksum   text NOT NULL,
			applied_at timestamptz NOT NULL
		)`).Error; err != nil {
			return err
		}
		var applied []AppliedMigration
		if err := tx.Order("version").Find(&applied).Error; err != nil {
			return err
		}
		if len(applied) > len(migrations) {
			return fmt.Errorf("the database is at version %d but this server only knows %d migrations: it is older than the database",
				applied[len(applied)-1].Version, len(migrations))
		}
		for i, row := range applied {
			if m := migrations[i]; row.Version != m.Version || row.Checksum != m.Checksum {
				return fmt.Errorf("migration %04d_%s was changed after it was applied: add a new migration instead of editing it", m.Version, m.Name)
			}
		}
		for _, m := range migrations[len(applied):] {
			start := time.Now()
			if err := tx.Exec(m.SQL).Error; err != nil {
				return fmt.Errorf("migration %04d_%s: %w", m.Version, m.Name, err)
			}
			row := AppliedMigration{Version: m.Version, Name: m.Name, Checksum: m.Checksum, AppliedAt: time.Now().UTC()}
			if err := tx.Create(&row).Error; err != nil {
				return err
			}
			slog.Info("database migration applied", "version", m.Version, "name", m.Name, "duration_ms", time.Since(start).Milliseconds())
		}
		return nil
	})
	if err != nil {
		return fmt.Errorf("database migration failed: %w", err)
	}
	return nil
}

// SchemaVersion returns the number of the newest applied migration, 0 for an empty database.
func SchemaVersion(g *gorm.DB) (int, error) {
	var version int
	err := g.Raw(`SELECT COALESCE(MAX(version), 0) FROM schema_migrations`).Scan(&version).Error
	return version, err
}
