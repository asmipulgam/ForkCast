-- +goose Up
CREATE TABLE deadlines (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    -- Canvas's own ID. Classmates share assignments, so it's unique per student.
    source_uid  text NOT NULL,
    course_name text NOT NULL,
    title       text NOT NULL,
    due_at      timestamptz NOT NULL,
    done_at     timestamptz,
    -- Set when an assignment disappears from Canvas.
    removed_at  timestamptz,
    created_at  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (user_id, source_uid)
);
CREATE INDEX deadlines_user_id_due_at ON deadlines (user_id, due_at);

ALTER TABLE users
    ADD COLUMN canvas_synced_at timestamptz,
    -- How many times in a row Canvas has refused the link.
    ADD COLUMN canvas_failures integer NOT NULL DEFAULT 0;

-- +goose Down
ALTER TABLE users DROP COLUMN canvas_failures, DROP COLUMN canvas_synced_at;
DROP TABLE deadlines;