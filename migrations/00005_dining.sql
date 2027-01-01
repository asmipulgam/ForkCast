-- +goose Up
-- Hours copied from the sheets ASU publishes. When two schedules cover a day,
-- the shorter one wins, so a break replaces the semester around it.
CREATE TABLE dining_schedules (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    hall_id    uuid NOT NULL REFERENCES dining_halls (id) ON DELETE CASCADE,
    starts_on  date NOT NULL,
    ends_on    date NOT NULL,
    -- 1 is Monday and 7 is Sunday.
    weekdays   integer[] NOT NULL DEFAULT '{1,2,3,4,5,6,7}',
    -- Arizona wall-clock times, HH:mm. Null means closed.
    opens      text CHECK (opens ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
    closes     text CHECK (closes ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
    source_url text NOT NULL,
    CHECK (starts_on <= ends_on),
    CHECK ((opens IS NULL) = (closes IS NULL)),
    UNIQUE (hall_id, starts_on, ends_on, weekdays)
);

-- An admin's fix for one day. It beats every schedule. Null times mean closed.
CREATE TABLE dining_corrections (
    hall_id   uuid NOT NULL REFERENCES dining_halls (id) ON DELETE CASCADE,
    day       date NOT NULL,
    opens_at  timestamptz,
    closes_at timestamptz,
    PRIMARY KEY (hall_id, day),
    CHECK ((opens_at IS NULL) = (closes_at IS NULL)),
    CHECK (opens_at < closes_at)
);

-- Counts only. Where a student has been is never stored here.
CREATE TABLE dining_visits (
    user_id       uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    hall_id       uuid NOT NULL REFERENCES dining_halls (id) ON DELETE CASCADE,
    visits        integer NOT NULL DEFAULT 1,
    last_visit_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, hall_id)
);

-- The last day each daily job ran.
CREATE TABLE job_runs (
    name   text PRIMARY KEY,
    ran_on date NOT NULL
);

-- +goose Down
DROP TABLE job_runs;
DROP TABLE dining_visits;
DROP TABLE dining_corrections;
DROP TABLE dining_schedules;
