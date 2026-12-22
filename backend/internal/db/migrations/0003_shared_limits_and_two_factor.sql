-- Rate limits shared by every copy of the API, email verification and two-factor sign-in.

-- One row per limiter and client. Unlogged: the counts live for minutes, so losing them in a crash
-- is fine, and skipping the write-ahead log keeps every request cheap.
CREATE UNLOGGED TABLE rate_limits (
    key      text PRIMARY KEY,
    count    bigint NOT NULL,
    reset_at timestamptz NOT NULL
);
CREATE INDEX idx_rate_limits_reset_at ON rate_limits (reset_at);

ALTER TABLE users
    ADD COLUMN email_verified_at     timestamptz,
    -- Encrypted with a key that is not in the database (TWO_FACTOR_KEY).
    ADD COLUMN totp_secret           bytea,
    -- Set once the player proved their app works. A secret without it is an unfinished setup.
    ADD COLUMN two_factor_enabled_at timestamptz,
    -- The last time step a code was accepted for, so no code works twice.
    ADD COLUMN totp_last_step        bigint NOT NULL DEFAULT 0;

CREATE TABLE recovery_codes (
    id        bigserial PRIMARY KEY,
    user_id   bigint NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    -- SHA-256 of the code. The codes are random, so a fast hash is enough.
    code_hash bytea NOT NULL,
    used_at   timestamptz
);
CREATE UNIQUE INDEX idx_recovery_codes_user_code ON recovery_codes (user_id, code_hash);
