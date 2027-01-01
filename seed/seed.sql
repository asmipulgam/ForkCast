-- Safe to run again.
INSERT INTO buildings (name) VALUES
    ('Coor Hall'), ('Wexler Hall'), ('Durham Hall'), ('Hayden Library'),
    ('Memorial Union'), ('Noble Library'), ('Fitness complex')
ON CONFLICT (name) DO NOTHING;

-- Locations are from OpenStreetMap. Barrett and Hassayampa are the middle of
-- their housing complexes, so check those two on campus.
INSERT INTO dining_halls (name, icon, latitude, longitude) VALUES
    ('Barrett', 'burger', 33.4157, -111.9274), ('Manzanita', 'bowl', 33.42247, -111.93007),
    ('Tooker House', 'pizza', 33.4232, -111.93226), ('Hassayampa', 'mug', 33.4163, -111.9289)
ON CONFLICT (name) DO UPDATE SET latitude = excluded.latitude, longitude = excluded.longitude;

-- Must match interestNames in app/lib/screens/setup_screen.dart.
INSERT INTO interests (name) VALUES
    ('Fitness'), ('Art'), ('Music'), ('Tech'),
    ('Volunteering'), ('Culture'), ('Outdoors')
ON CONFLICT (name) DO NOTHING;