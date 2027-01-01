-- +goose Up
CREATE TABLE class_sessions (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    building_id uuid NOT NULL REFERENCES buildings (id),
    course_name text NOT NULL,
    rrule       text NOT NULL,
    -- Arizona wall-clock times, HH:mm
    start_time  text NOT NULL,
    end_time    text NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CHECK (start_time < end_time)
);
CREATE INDEX class_sessions_user_id ON class_sessions (user_id);

-- One row for each single day a student skips.
CREATE TABLE class_skips (
    class_id uuid NOT NULL REFERENCES class_sessions (id) ON DELETE CASCADE,
    day      date NOT NULL,
    PRIMARY KEY (class_id, day)
);

-- +goose Down
DROP TABLE class_skips;
DROP TABLE class_sessions;