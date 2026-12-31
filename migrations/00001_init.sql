-- +goose Up
CREATE TABLE users (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    google_sub      text NOT NULL UNIQUE,
    email           text NOT NULL,
    name            text NOT NULL,
    role            text NOT NULL DEFAULT 'student' CHECK (role IN ('student', 'admin')),
    location_opt_in boolean NOT NULL DEFAULT false,
    has_bike        boolean NOT NULL DEFAULT false,
    setup_complete  boolean NOT NULL DEFAULT false,
    -- Arizona wall-clock times, HH:mm
    quiet_start     text NOT NULL DEFAULT '22:00' CHECK (quiet_start ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
    quiet_end       text NOT NULL DEFAULT '07:00' CHECK (quiet_end ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
    nudge_briefing  boolean NOT NULL DEFAULT true,
    nudge_deadlines boolean NOT NULL DEFAULT true,
    nudge_travel    boolean NOT NULL DEFAULT true,
    nudge_dining    boolean NOT NULL DEFAULT true,
    nudge_events    boolean NOT NULL DEFAULT true,
    created_at      timestamptz NOT NULL DEFAULT now()
);

-- One row per refresh token ever issued. All tokens that descend from the same
-- sign-in share a session_id, so the whole session can be revoked at once.
CREATE TABLE refresh_tokens (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    session_id uuid NOT NULL,
    token_hash bytea NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    used_at    timestamptz,
    revoked_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX refresh_tokens_user_id ON refresh_tokens (user_id);
CREATE INDEX refresh_tokens_session_id ON refresh_tokens (session_id);

CREATE TABLE buildings (
    id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name      text NOT NULL UNIQUE,
    latitude  double precision,
    longitude double precision
);

CREATE TABLE dining_halls (
    id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name      text NOT NULL UNIQUE,
    icon      text NOT NULL CHECK (icon IN ('bowl', 'pizza', 'burger', 'mug')),
    latitude  double precision,
    longitude double precision
);

CREATE TABLE interests (
    id   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name text NOT NULL UNIQUE
);

CREATE TABLE user_interests (
    user_id     uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    interest_id uuid NOT NULL REFERENCES interests (id) ON DELETE CASCADE,
    score       real NOT NULL DEFAULT 1,
    PRIMARY KEY (user_id, interest_id)
);

-- +goose Down
DROP TABLE user_interests;
DROP TABLE interests;
DROP TABLE dining_halls;
DROP TABLE buildings;
DROP TABLE refresh_tokens;
DROP TABLE users;