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