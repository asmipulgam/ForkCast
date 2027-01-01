-- name: UpsertGoogleUser :one
INSERT INTO users (google_sub, email, name)
VALUES ($1, $2, $3)
ON CONFLICT (google_sub) DO UPDATE SET email = excluded.email, name = excluded.name
RETURNING *;

-- name: GetUser :one
SELECT * FROM users WHERE id = $1;

-- name: DeleteUser :execrows
DELETE FROM users WHERE id = $1;

-- name: UpdateSettings :one
-- A null argument means "leave this setting alone".
UPDATE users SET
    location_opt_in = coalesce(sqlc.narg('location_opt_in'), location_opt_in),
    has_bike        = coalesce(sqlc.narg('has_bike'), has_bike),
    setup_complete  = coalesce(sqlc.narg('setup_complete'), setup_complete),
    quiet_start     = coalesce(sqlc.narg('quiet_start'), quiet_start),
    quiet_end       = coalesce(sqlc.narg('quiet_end'), quiet_end),
    nudge_briefing  = coalesce(sqlc.narg('nudge_briefing'), nudge_briefing),
    nudge_deadlines = coalesce(sqlc.narg('nudge_deadlines'), nudge_deadlines),
    nudge_travel    = coalesce(sqlc.narg('nudge_travel'), nudge_travel),
    nudge_dining    = coalesce(sqlc.narg('nudge_dining'), nudge_dining),
    nudge_events    = coalesce(sqlc.narg('nudge_events'), nudge_events)
WHERE id = sqlc.arg('id')
RETURNING *;

-- name: CreateRefreshToken :exec
INSERT INTO refresh_tokens (user_id, session_id, token_hash, expires_at)
VALUES ($1, $2, $3, $4);

-- name: LockRefreshToken :one
-- FOR UPDATE makes two simultaneous refreshes take turns.
SELECT * FROM refresh_tokens WHERE token_hash = $1 FOR UPDATE;

-- name: MarkRefreshTokenUsed :exec
UPDATE refresh_tokens SET used_at = now() WHERE id = $1;

-- name: RevokeSession :exec
UPDATE refresh_tokens SET revoked_at = now()
WHERE session_id = $1 AND revoked_at IS NULL;

-- name: RevokeSessionByToken :exec
UPDATE refresh_tokens SET revoked_at = now()
WHERE revoked_at IS NULL AND session_id = (
    SELECT t.session_id FROM refresh_tokens t WHERE t.token_hash = $1 AND t.user_id = $2
);

-- name: ListUserInterests :many
SELECT i.name FROM interests i
JOIN user_interests ui ON ui.interest_id = i.id
WHERE ui.user_id = $1
ORDER BY i.name;

-- name: CountInterests :one
SELECT count(*) FROM interests WHERE name = ANY(@names::text[]);

-- name: RemoveOtherInterests :exec
DELETE FROM user_interests ui USING interests i
WHERE ui.interest_id = i.id AND ui.user_id = @user_id AND i.name <> ALL(@names::text[]);

-- name: AddInterests :exec
INSERT INTO user_interests (user_id, interest_id)
SELECT @user_id, i.id FROM interests i WHERE i.name = ANY(@names::text[])
ON CONFLICT DO NOTHING;

-- name: ListBuildings :many
SELECT id, name FROM buildings ORDER BY name;

-- name: ListClasses :many
SELECT c.id, c.course_name, b.name AS building_name, c.rrule, c.start_time, c.end_time,
    ARRAY(
        SELECT to_char(s.day, 'YYYY-MM-DD') FROM class_skips s
        WHERE s.class_id = c.id ORDER BY s.day
    )::text[] AS skipped_dates
FROM class_sessions c
JOIN buildings b ON b.id = c.building_id
WHERE c.user_id = $1
ORDER BY c.start_time, c.course_name;

-- name: CreateClass :one
-- Returns no row when the building doesn't exist.
INSERT INTO class_sessions (user_id, building_id, course_name, rrule, start_time, end_time)
SELECT @user_id, b.id, @course_name, @rrule, @start_time, @end_time
FROM buildings b WHERE b.id = @building_id
RETURNING id, (SELECT name FROM buildings WHERE buildings.id = building_id)::text AS building_name;

-- name: DeleteClass :execrows
DELETE FROM class_sessions WHERE id = $1 AND user_id = $2;

-- name: SkipClass :execrows
-- Skipping the same day twice is fine and still counts as one row.
INSERT INTO class_skips (class_id, day)
SELECT c.id, to_date(@day::text, 'YYYY-MM-DD') FROM class_sessions c
WHERE c.id = @id AND c.user_id = @user_id
ON CONFLICT (class_id, day) DO UPDATE SET day = excluded.day;

-- name: SetCanvasFeed :one
-- A null feed disconnects Canvas. A feed that isn't synced yet is picked up by
-- the next hourly sync check.
UPDATE users SET canvas_feed = @canvas_feed, canvas_failures = 0,
    canvas_synced_at = CASE WHEN @synced::bool THEN now() END
WHERE id = @id
RETURNING *;

-- name: ClaimCanvasSync :one
-- Picks one student whose last sync is over an hour old. Claiming the row first
-- means two servers never sync the same student at once.
UPDATE users SET canvas_synced_at = now()
WHERE id = (
    SELECT u.id FROM users u
    WHERE u.canvas_feed IS NOT NULL
        AND (u.canvas_synced_at IS NULL OR u.canvas_synced_at < now() - interval '1 hour')
    ORDER BY u.canvas_synced_at NULLS FIRST
    LIMIT 1 FOR UPDATE SKIP LOCKED
)
RETURNING id, canvas_feed;

-- name: CanvasAccepted :execrows
-- Changes no row when the student replaced or removed the link meanwhile.
UPDATE users SET canvas_failures = 0 WHERE id = $1 AND canvas_feed = $2;

-- name: CanvasRefused :exec
-- The third refusal in a row disconnects Canvas, so the app asks for a new link.
UPDATE users SET canvas_failures = canvas_failures + 1,
    canvas_feed = CASE WHEN canvas_failures < 2 THEN canvas_feed END
WHERE id = $1 AND canvas_feed = $2;

-- name: UpsertDeadlines :exec
-- Leaves done_at alone, so finished work stays finished.
INSERT INTO deadlines (user_id, source_uid, course_name, title, due_at)
SELECT @user_id, unnest(@uids::text[]), unnest(@courses::text[]), unnest(@titles::text[]), unnest(@dues::timestamptz[])
ON CONFLICT (user_id, source_uid) DO UPDATE SET
    course_name = excluded.course_name, title = excluded.title, due_at = excluded.due_at, removed_at = NULL;

-- name: RemoveMissingDeadlines :exec
-- Canvas drops old assignments from the feed, so only upcoming ones count.
UPDATE deadlines SET removed_at = now()
WHERE user_id = @user_id AND removed_at IS NULL AND due_at > now() AND source_uid <> ALL(@uids::text[]);

-- name: DeleteDeadlines :exec
DELETE FROM deadlines WHERE user_id = $1;

-- name: ListDeadlines :many
-- Open work due soon or missed in the last week, plus work finished in the last
-- week. Work that was already late when Canvas was connected stays hidden.
SELECT id, course_name, title, due_at, done_at FROM deadlines
WHERE user_id = @user_id AND removed_at IS NULL AND CASE
    WHEN done_at IS NULL THEN due_at > created_at
        AND due_at BETWEEN now() - interval '7 days' AND now() + make_interval(days => @days::int)
    ELSE done_at > now() - interval '7 days'
END
ORDER BY due_at, title;

-- name: SetDeadlineDone :execrows
UPDATE deadlines SET done_at = CASE WHEN @done::bool THEN coalesce(done_at, now()) END
WHERE id = @id AND user_id = @user_id AND removed_at IS NULL;

-- name: ListHalls :many
SELECT * FROM dining_halls ORDER BY name;

-- name: ListSchedules :many
-- Shortest schedule first.
SELECT hall_id, opens, closes FROM dining_schedules
WHERE to_date(@day::text, 'YYYY-MM-DD') BETWEEN starts_on AND ends_on
    AND extract(isodow FROM to_date(@day::text, 'YYYY-MM-DD'))::int = ANY (weekdays)
ORDER BY ends_on - starts_on, starts_on DESC, id;

-- name: ListCorrections :many
SELECT hall_id, opens_at, closes_at FROM dining_corrections
WHERE day = to_date(@day::text, 'YYYY-MM-DD');

-- name: CorrectHours :execrows
INSERT INTO dining_corrections (hall_id, day, opens_at, closes_at)
SELECT h.id, to_date(@day::text, 'YYYY-MM-DD'), sqlc.narg('opens_at')::timestamptz, sqlc.narg('closes_at')::timestamptz
FROM dining_halls h WHERE h.id = @hall_id
ON CONFLICT (hall_id, day) DO UPDATE SET opens_at = excluded.opens_at, closes_at = excluded.closes_at;

-- name: AddVisit :exec
INSERT INTO dining_visits (user_id, hall_id) VALUES ($1, $2)
ON CONFLICT (user_id, hall_id) DO UPDATE SET visits = dining_visits.visits + 1, last_visit_at = now();

-- name: FavoriteHall :one
SELECT hall_id, visits FROM dining_visits WHERE user_id = $1
ORDER BY visits DESC, last_visit_at DESC LIMIT 1;

-- name: ClaimDailyJob :execrows
-- Changes a row only the first time a job asks each day, across all servers.
INSERT INTO job_runs (name, ran_on) VALUES (@name, to_date(@day::text, 'YYYY-MM-DD'))
ON CONFLICT (name) DO UPDATE SET ran_on = excluded.ran_on WHERE job_runs.ran_on < excluded.ran_on;

-- name: HasHoursSource :one
SELECT EXISTS (SELECT 1 FROM dining_schedules WHERE source_url = $1);
