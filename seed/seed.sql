-- Safe to run again: existing rows are left alone.
INSERT INTO buildings (name) VALUES
    ('Coor Hall'), ('Wexler Hall'), ('Durham Hall'), ('Hayden Library'),
    ('Memorial Union'), ('Noble Library'), ('Fitness complex')
ON CONFLICT (name) DO NOTHING;

INSERT INTO dining_halls (name, icon) VALUES
    ('Barrett', 'burger'), ('Manzanita', 'bowl'),
    ('Tooker House', 'pizza'), ('Hassayampa', 'mug')
ON CONFLICT (name) DO NOTHING;

-- Must match interestNames in app/lib/screens/setup_screen.dart.
INSERT INTO interests (name) VALUES
    ('Fitness'), ('Art'), ('Music'), ('Tech'),
    ('Volunteering'), ('Culture'), ('Outdoors')
ON CONFLICT (name) DO NOTHING;