-- Dining hall hours, copied by hand from the sheet linked on
-- https://sundevilhospitality.asu.edu/hours-locations/tempe
--
-- When ASU publishes a new sheet, add a block like this one with its link and
-- dates, then run: make seed. Leave opens and closes null for closed days.
-- weekdays: 1 is Monday and 7 is Sunday. If two blocks cover the same day, the
-- one with fewer days wins, so breaks can sit inside a semester.

-- Winter break, December 14, 2026 to January 10, 2027
INSERT INTO dining_schedules (hall_id, starts_on, ends_on, weekdays, opens, closes, source_url)
SELECT h.id, s.starts_on::date, s.ends_on::date, s.weekdays::int[], s.opens, s.closes,
    'https://sundevilhospitality.asu.edu/sites/g/files/litvpz701/files/2026-12/1126-Winter-Break-Hours-Tempe%20%282%29.pdf'
FROM (VALUES
    ('Barrett',      '2026-12-14', '2027-01-09', '{1,2,3,4,5,6,7}', NULL,    NULL),
    ('Barrett',      '2027-01-10', '2027-01-10', '{7}',             '16:00', '20:00'),
    ('Hassayampa',   '2026-12-14', '2027-01-09', '{1,2,3,4,5,6,7}', NULL,    NULL),
    ('Hassayampa',   '2027-01-10', '2027-01-10', '{7}',             '16:00', '20:00'),
    ('Manzanita',    '2026-12-14', '2027-01-09', '{1,2,3,4,5,6,7}', NULL,    NULL),
    ('Manzanita',    '2027-01-10', '2027-01-10', '{7}',             '16:00', '20:00'),
    ('Tooker House', '2026-12-14', '2027-01-09', '{1,2,3,4,5,6,7}', NULL,    NULL),
    ('Tooker House', '2027-01-10', '2027-01-10', '{7}',             '16:00', '20:00')
) AS s (hall, starts_on, ends_on, weekdays, opens, closes)
JOIN dining_halls h ON h.name = s.hall
-- Running this again applies any edits above.
ON CONFLICT (hall_id, starts_on, ends_on, weekdays) DO UPDATE SET
    opens = excluded.opens, closes = excluded.closes, source_url = excluded.source_url;
