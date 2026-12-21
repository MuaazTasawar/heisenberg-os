-- The schema of v1.1.0, as GORM's AutoMigrate created it. Every statement is a no-op on a database
-- that already has it, so databases from before versioned migrations upgrade in place.

CREATE TABLE IF NOT EXISTS users (
    id            bigserial PRIMARY KEY,
    created_at    timestamptz,
    updated_at    timestamptz,
    deleted_at    timestamptz,
    username      text NOT NULL,
    email         text NOT NULL,
    password_hash text NOT NULL,
    alias         text,
    token_version bigint NOT NULL DEFAULT 0
);
-- v1.0.0 databases have no token_version yet.
ALTER TABLE users ADD COLUMN IF NOT EXISTS token_version bigint NOT NULL DEFAULT 0;
CREATE INDEX IF NOT EXISTS idx_users_deleted_at ON users (deleted_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_username ON users (username);
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email ON users (email);

CREATE TABLE IF NOT EXISTS empires (
    id              bigserial PRIMARY KEY,
    created_at      timestamptz,
    updated_at      timestamptz,
    deleted_at      timestamptz,
    user_id         bigint,
    name            text,
    purity_rating   numeric,
    batch_yield     numeric,
    dirty_money     numeric,
    clean_money     numeric,
    heat_level      numeric,
    heat_updated_at timestamptz,
    territory_count bigint,
    CONSTRAINT fk_users_empire FOREIGN KEY (user_id) REFERENCES users (id)
);
CREATE INDEX IF NOT EXISTS idx_empires_deleted_at ON empires (deleted_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_empires_user_id ON empires (user_id);

CREATE TABLE IF NOT EXISTS front_businesses (
    id              bigserial PRIMARY KEY,
    created_at      timestamptz,
    updated_at      timestamptz,
    deleted_at      timestamptz,
    empire_id       bigint,
    name            text,
    type            text,
    revenue         numeric,
    suspicion       numeric,
    is_active       boolean,
    shutdown_reason text,
    CONSTRAINT fk_empires_front_businesses FOREIGN KEY (empire_id) REFERENCES empires (id)
);
CREATE INDEX IF NOT EXISTS idx_front_businesses_deleted_at ON front_businesses (deleted_at);
CREATE INDEX IF NOT EXISTS idx_front_businesses_empire_id ON front_businesses (empire_id);

CREATE TABLE IF NOT EXISTS transactions (
    id          bigserial PRIMARY KEY,
    created_at  timestamptz,
    updated_at  timestamptz,
    deleted_at  timestamptz,
    empire_id   bigint,
    amount      numeric,
    type        text,
    description text,
    business_id bigint,
    flagged     boolean,
    flag_reason text,
    risk_score  numeric
);
CREATE INDEX IF NOT EXISTS idx_transactions_deleted_at ON transactions (deleted_at);
CREATE INDEX IF NOT EXISTS idx_transactions_empire_id ON transactions (empire_id);

CREATE TABLE IF NOT EXISTS legal_cases (
    id         bigserial PRIMARY KEY,
    created_at timestamptz,
    updated_at timestamptz,
    deleted_at timestamptz,
    empire_id  bigint,
    charge     text,
    evidence   text,
    status     text,
    severity   bigint,
    risk       text,
    advice     text,
    defense    text
);
CREATE INDEX IF NOT EXISTS idx_legal_cases_deleted_at ON legal_cases (deleted_at);
CREATE INDEX IF NOT EXISTS idx_legal_cases_empire_id ON legal_cases (empire_id);

CREATE TABLE IF NOT EXISTS dea_threats (
    id              bigserial PRIMARY KEY,
    created_at      timestamptz,
    updated_at      timestamptz,
    deleted_at      timestamptz,
    empire_id       bigint,
    threat_score    numeric,
    evidence_count  bigint,
    lead_agent      text,
    is_active       boolean,
    risk_level      text,
    prediction      text,
    recommendation  text,
    source          text
);
CREATE INDEX IF NOT EXISTS idx_dea_threats_deleted_at ON dea_threats (deleted_at);
CREATE INDEX IF NOT EXISTS idx_dea_threats_empire_id ON dea_threats (empire_id);

-- "This player's rows, newest first", which every list in the API asks for.
CREATE INDEX IF NOT EXISTS idx_transactions_empire_newest ON transactions (empire_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_legal_cases_empire_newest ON legal_cases (empire_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_dea_threats_empire_newest ON dea_threats (empire_id, created_at DESC, id DESC);
