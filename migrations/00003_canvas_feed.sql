-- +goose Up
-- The encrypted calendar feed link. Null means Canvas isn't connected.
ALTER TABLE users ADD COLUMN canvas_feed bytea;

-- +goose Down
ALTER TABLE users DROP COLUMN canvas_feed;
