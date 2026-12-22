package db

import (
	"fmt"
	"sort"
	"strings"
	"sync"
	"testing"
	"testing/fstest"

	"github.com/heisenberg-os/backend/internal/models"
	"gorm.io/gorm"
)

func TestTheEmbeddedMigrationsLoad(t *testing.T) {
	migrations, err := Migrations()
	if err != nil {
		t.Fatal(err)
	}
	if len(migrations) < 2 || migrations[0].Name != "baseline" {
		t.Fatalf("unexpected migrations: %+v", migrations)
	}
	for i, m := range migrations {
		if m.Version != i+1 || len(m.Checksum) != 64 || strings.TrimSpace(m.SQL) == "" {
			t.Errorf("migration %d is malformed: %+v", i, m)
		}
		if strings.Contains(strings.ToUpper(m.SQL), "CONCURRENTLY") {
			t.Errorf("%04d_%s uses CONCURRENTLY, which cannot run inside the migration transaction", m.Version, m.Name)
		}
	}
}

func TestMigrationFilesMustBeNamedAndNumberedProperly(t *testing.T) {
	file := &fstest.MapFile{Data: []byte("SELECT 1;")}
	for name, files := range map[string]fstest.MapFS{
		"must be named like":    {"m/0001_ok.sql": file, "m/notes.txt": file},
		"share version 1":       {"m/0001_a.sql": file, "m/0001_b.sql": file},
		"0002 is missing":       {"m/0001_a.sql": file, "m/0003_c.sql": file},
		"0001 is missing":       {"m/0002_b.sql": file},
		"must be named like 01": {"m/01_short.sql": file},
	} {
		want := strings.TrimSuffix(name, " 01")
		if _, err := loadMigrations(files, "m"); err == nil || !strings.Contains(err.Error(), want) {
			t.Errorf("%s: got %v", name, err)
		}
	}
	got, err := loadMigrations(fstest.MapFS{"m/0002_b.sql": file, "m/0001_a.sql": file}, "m")
	if err != nil || len(got) != 2 || got[0].Name != "a" || got[1].Name != "b" {
		t.Errorf("migrations must come back in order: %+v %v", got, err)
	}
}

// --------------------------------------------------------------------- with a database

// freshSchema returns a connection to an empty schema that is dropped after the test.
func freshSchema(t *testing.T, schema string) *gorm.DB {
	t.Helper()
	raw := testURL(t)
	dropSchema(t, raw, schema)
	t.Cleanup(func() { dropSchema(t, raw, schema) })
	boot, err := Open(raw)
	if err != nil {
		t.Fatal(err)
	}
	defer closeDB(boot)
	if err := EnsureSchema(boot, schema); err != nil {
		t.Fatal(err)
	}
	dsn, err := WithSchema(raw, schema)
	if err != nil {
		t.Fatal(err)
	}
	g, err := Open(dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { closeDB(g) })
	return g
}

var allModels = []any{&models.User{}, &models.Empire{}, &models.FrontBusiness{}, &models.Transaction{},
	&models.LegalCase{}, &models.DEAThreat{}, &models.PasswordReset{},
	&models.RecoveryCode{}, &models.RateLimit{}}

type column struct{ Table, Name, Type, Nullable, Default string }

func columns(t *testing.T, g *gorm.DB) map[string]column {
	t.Helper()
	var rows []column
	if err := g.Raw(`SELECT table_name AS "table", column_name AS name, data_type AS type, is_nullable AS nullable,
		COALESCE(column_default, '') AS "default"
		FROM information_schema.columns WHERE table_schema = current_schema() AND table_name <> 'schema_migrations'`).Scan(&rows).Error; err != nil {
		t.Fatal(err)
	}
	out := map[string]column{}
	for _, c := range rows {
		if strings.HasPrefix(c.Default, "nextval(") {
			c.Default = "serial" // the sequence names differ between schemas
		}
		out[c.Table+"."+c.Name] = c
	}
	return out
}

func indexes(t *testing.T, g *gorm.DB) map[string]bool {
	t.Helper()
	var names []string
	if err := g.Raw(`SELECT indexname FROM pg_indexes WHERE schemaname = current_schema()`).Scan(&names).Error; err != nil {
		t.Fatal(err)
	}
	out := map[string]bool{}
	for _, n := range names {
		out[n] = true
	}
	return out
}

// The models are no longer used to create tables, so this is what keeps them and the SQL in step:
// the migrations must build exactly the columns GORM's AutoMigrate derives from the models, with
// every index it would create.
func TestTheMigrationsBuildWhatTheModelsDescribe(t *testing.T) {
	migrated := freshSchema(t, "db_mig_sql")
	if err := Migrate(migrated); err != nil {
		t.Fatal(err)
	}
	derived := freshSchema(t, "db_mig_models")
	if err := derived.AutoMigrate(allModels...); err != nil {
		t.Fatal(err)
	}

	want, got := columns(t, derived), columns(t, migrated)
	var problems []string
	for key, w := range want {
		g, ok := got[key]
		switch {
		case !ok:
			problems = append(problems, "missing column "+key)
		case g.Type != w.Type || g.Nullable != w.Nullable || (w.Default != "" && g.Default != w.Default):
			problems = append(problems, fmt.Sprintf("%s is %+v, the model says %+v", key, g, w))
		}
	}
	for key := range got {
		if _, ok := want[key]; !ok {
			problems = append(problems, "column "+key+" is not in any model")
		}
	}
	gotIndexes := indexes(t, migrated)
	for name := range indexes(t, derived) {
		if !gotIndexes[name] && !strings.HasSuffix(name, "_pkey") && !strings.HasSuffix(name, "_key") {
			problems = append(problems, "missing index "+name)
		}
	}
	sort.Strings(problems)
	for _, p := range problems {
		t.Error(p)
	}
}

func TestADatabaseFromBeforeVersionedMigrationsIsUpgradedInPlace(t *testing.T) {
	g := freshSchema(t, "db_mig_legacy")
	// v1.0.0: tables made by AutoMigrate, without anything added since
	if err := g.AutoMigrate(&models.User{}, &models.Empire{}, &models.FrontBusiness{}, &models.Transaction{},
		&models.LegalCase{}, &models.DEAThreat{}); err != nil {
		t.Fatal(err)
	}
	for _, statement := range []string{
		`ALTER TABLE users DROP COLUMN token_version`,
		`ALTER TABLE users DROP COLUMN leaderboard_hidden`,
		`ALTER TABLE users DROP COLUMN email_verified_at, DROP COLUMN totp_secret, DROP COLUMN two_factor_enabled_at, DROP COLUMN totp_last_step`,
		`INSERT INTO users (username, email, password_hash, alias) VALUES ('walter', 'walter@example.com', 'x', 'Heisenberg')`,
	} {
		if err := g.Exec(statement).Error; err != nil {
			t.Fatal(err)
		}
	}

	if err := Migrate(g); err != nil {
		t.Fatal(err)
	}
	var user models.User
	if err := g.Where("username = ?", "walter").Take(&user).Error; err != nil || user.Alias != "Heisenberg" || user.TokenVersion != 0 || user.LeaderboardHidden ||
		user.EmailVerifiedAt != nil || user.TwoFactorEnabledAt != nil {
		t.Errorf("the existing player must survive with defaults for the new columns: %+v %v", user, err)
	}
	if v, err := SchemaVersion(g); err != nil || v < 3 {
		t.Errorf("schema version %d %v", v, err)
	}
}

func TestMigrateIsRepeatableAndSafeWhenServersStartTogether(t *testing.T) {
	g := freshSchema(t, "db_mig_race")
	errs := make([]error, 5)
	var wg sync.WaitGroup
	for i := range errs {
		wg.Add(1)
		go func() { defer wg.Done(); errs[i] = Migrate(g) }()
	}
	wg.Wait()
	for i, err := range errs {
		if err != nil {
			t.Errorf("server %d: %v", i, err)
		}
	}
	migrations, _ := Migrations()
	var count int64
	g.Model(&AppliedMigration{}).Count(&count)
	if int(count) != len(migrations) {
		t.Errorf("%d migrations recorded, want each of the %d exactly once", count, len(migrations))
	}
	if err := Migrate(g); err != nil {
		t.Errorf("a second run must find nothing to do: %v", err)
	}
}

func TestMigrateRefusesADatabaseThatDoesNotMatchTheFiles(t *testing.T) {
	g := freshSchema(t, "db_mig_refuse")
	first := []Migration{{Version: 1, Name: "one", SQL: "CREATE TABLE one (id int)", Checksum: "a"}}
	if err := migrate(g, first); err != nil {
		t.Fatal(err)
	}

	edited := []Migration{{Version: 1, Name: "one", SQL: "CREATE TABLE one (id bigint)", Checksum: "b"}}
	if err := migrate(g, edited); err == nil || !strings.Contains(err.Error(), "was changed after it was applied") {
		t.Errorf("an edited migration must be refused: %v", err)
	}
	if err := migrate(g, nil); err == nil || !strings.Contains(err.Error(), "older than the database") {
		t.Errorf("an older server must refuse a newer database: %v", err)
	}

	// a failing migration leaves nothing behind: not its own changes, not the ones before it
	failing := append(first,
		Migration{Version: 2, Name: "two", SQL: "CREATE TABLE two (id int)", Checksum: "c"},
		Migration{Version: 3, Name: "three", SQL: "THIS IS NOT SQL", Checksum: "d"})
	if err := migrate(g, failing); err == nil || !strings.Contains(err.Error(), "0003_three") {
		t.Errorf("the failing migration must be named: %v", err)
	}
	if g.Migrator().HasTable("two") {
		t.Error("migration 2 must be rolled back together with migration 3")
	}
	if v, _ := SchemaVersion(g); v != 1 {
		t.Errorf("schema version %d, want 1", v)
	}
}
