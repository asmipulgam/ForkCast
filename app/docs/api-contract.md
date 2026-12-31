# What the app expects from the Go API

Conventions follow the product document: JSON under `/api/v1`, instants in UTC
ISO 8601, `Authorization: Bearer <JWT>`, and errors as
`{"error": "...", "message": "..."}`. For 4xx errors the app shows `message` to
the student, so write it for them. `lib/data/mock_backend.dart` is a working
example of every response.

`start_time`, `end_time`, `quiet_start` and `quiet_end` are Arizona wall-clock
times written `HH:mm`.

## Endpoints missing from the product document

| Endpoint | Needed for |
|---|---|
| `GET /buildings` → `[{id, name}]` | Building picker when adding a class |
| `DELETE /me/canvas-feed` | "Remove your Canvas link anytime" in the privacy notice |
| `GET /me/progress` | Level, XP, streak and badges |
| `GET /goals`, `DELETE /goals/{id}` | Goal card on Plan (only POST is listed) |
| `POST /classes/{id}/skip` `{date}` | Skipping one occurrence of a class |

Two more are needed later; the app does not call them yet:

- `DELETE /me/devices/{token}`: without it, a signed-out phone keeps receiving
  that student's notifications.
- `PUT /admin/buildings/{id}`: F15 lets admins correct buildings.

## Responses

| Request | Shape |
|---|---|
| `GET /me` | `id, name, role, location_opt_in, has_bike, quiet_start, quiet_end, canvas_connected, setup_complete, nudges{briefing, deadlines, travel, dining, events}` |
| `PATCH /me/settings` | Any of the settings above, including `setup_complete` and a partial `nudges`. Returns the `/me` shape |
| `PUT`, `DELETE /me/canvas-feed` | PUT sends `feed_url`. Both return the `/me` shape |
| `PUT /me/interests` | Sends `interests: [name]` |
| `GET /me/progress` | `level, level_name, xp, next_level_xp, streak_days, badges[{key, name, earned}]` with `key` one of `early_bird`, `streak`, `trophy` |
| `GET /deadlines?days=7` | `[{id, course_name, title, short_title?, due_at, done, done_at?, xp?, is_boss?, double_xp_today?}]`, including recently completed ones |
| `GET /classes` | `[{id, course_name, building_name, rrule, start_time, end_time, skipped_dates[yyyy-MM-dd]}]` |
| `POST /classes` | Sends `course_name, building_id, rrule, start_time, end_time` |
| `GET /activities` | `[{id, title, place?, note?, category, rrule?, starts_at, ends_at}]` |
| `GET /goals` | `[{id, category, times_per_week, done_this_week, next_at?}]`. An activity counts when its `category` equals the goal's |
| `GET /free-time?date=` | `[{starts_at, ends_at, ideas[{title, event_id?, starts_at, ends_at}]}]` |
| `GET /dining/halls` | `[{id, name, icon, opens_at, closes_at, usual_opens_at, usual_closes_at, is_closed, is_stale, note?, walk_minutes?}]`. `icon` is `bowl`, `pizza`, `burger` or `mug` |
| `GET /dining/favorite` | `{hall_id, visit_count}`; `hall_id` is null until one is known |
| `PUT /admin/dining/{id}/hours` | Sends `day, is_closed, opens_at, closes_at` |
| `GET /travel/next-class` | `class, building, starts_at, leave_by, recommended, arrives_late?, parking_minutes, temperature_f, options[{mode, minutes, route?, departs_at?, live?}]`, or `null` when no class is left today |
| `GET /briefing/today` | `weather{temperature_f, summary}, travel?` (as above), `quest?{title, due_at, suggested_start, minutes}` |
| `GET /events/recommended` | `[{id, title, interest?, goal?, tag?, starts_at, ends_at, free_from?, free_to?, walk_minutes?}]` |
| `POST /events/{id}/feedback` | Sends `action`: `like` or `dismiss`. The event then leaves the list |
| `POST /location/ping` | Sends `lat, lng, accuracy_m` |

## Rules only the server can enforce

- Check the Canvas host against an allowlist before fetching. The app only
  checks that the link looks like a feed, which protects no one.
- Reject admin routes for students. The app just hides the controls.
- Decide XP, streaks and double XP on the server.

## Open product questions

- The "First A" badge needs grades, but the product document says grades are
  never collected.
- The rules for XP, levels, streaks and double XP are not written down.
