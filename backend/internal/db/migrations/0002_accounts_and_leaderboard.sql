-- Password reset by email, and the leaderboard.

CREATE TABLE password_resets (
    id         bigserial PRIMARY KEY,
    user_id    bigint NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    -- SHA-256 of the token in the link. The token itself is never stored.
    token_hash bytea NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    used_at    timestamptz
);
CREATE UNIQUE INDEX idx_password_resets_token_hash ON password_resets (token_hash);
CREATE INDEX idx_password_resets_user ON password_resets (user_id, created_at DESC);

-- Players can keep their empire off the public leaderboard.
ALTER TABLE users ADD COLUMN leaderboard_hidden boolean NOT NULL DEFAULT false;

-- The leaderboard ranks by territories, then clean money.
CREATE INDEX idx_empires_ranking ON empires (territory_count DESC, clean_money DESC, id) WHERE deleted_at IS NULL;
