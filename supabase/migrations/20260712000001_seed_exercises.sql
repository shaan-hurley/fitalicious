-- Seed the shared exercise catalog with standard lifts.
-- Global rows: is_custom = false, created_by = null. Users add their own via
-- the app (is_custom = true, created_by = their id).

insert into public.exercises (name, muscle_group, equipment, is_custom) values
  -- Chest
  ('Barbell Bench Press',        'chest',     'barbell',    false),
  ('Incline Barbell Bench Press','chest',     'barbell',    false),
  ('Dumbbell Bench Press',       'chest',     'dumbbell',   false),
  ('Incline Dumbbell Press',     'chest',     'dumbbell',   false),
  ('Dumbbell Fly',               'chest',     'dumbbell',   false),
  ('Cable Fly',                  'chest',     'cable',      false),
  ('Push-Up',                    'chest',     'bodyweight', false),
  ('Machine Chest Press',        'chest',     'machine',    false),
  -- Back
  ('Deadlift',                   'back',      'barbell',    false),
  ('Barbell Row',                'back',      'barbell',    false),
  ('Dumbbell Row',               'back',      'dumbbell',   false),
  ('Pull-Up',                    'back',      'bodyweight', false),
  ('Chin-Up',                    'back',      'bodyweight', false),
  ('Lat Pulldown',               'back',      'cable',      false),
  ('Seated Cable Row',           'back',      'cable',      false),
  ('T-Bar Row',                  'back',      'barbell',    false),
  ('Face Pull',                  'back',      'cable',      false),
  -- Legs
  ('Back Squat',                 'legs',      'barbell',    false),
  ('Front Squat',                'legs',      'barbell',    false),
  ('Romanian Deadlift',          'legs',      'barbell',    false),
  ('Leg Press',                  'legs',      'machine',    false),
  ('Bulgarian Split Squat',      'legs',      'dumbbell',   false),
  ('Walking Lunge',              'legs',      'dumbbell',   false),
  ('Leg Extension',              'legs',      'machine',    false),
  ('Leg Curl',                   'legs',      'machine',    false),
  ('Hip Thrust',                 'legs',      'barbell',    false),
  ('Standing Calf Raise',        'legs',      'machine',    false),
  ('Seated Calf Raise',          'legs',      'machine',    false),
  -- Shoulders
  ('Overhead Press',             'shoulders', 'barbell',    false),
  ('Seated Dumbbell Press',      'shoulders', 'dumbbell',   false),
  ('Lateral Raise',              'shoulders', 'dumbbell',   false),
  ('Rear Delt Fly',              'shoulders', 'dumbbell',   false),
  ('Cable Lateral Raise',        'shoulders', 'cable',      false),
  ('Arnold Press',               'shoulders', 'dumbbell',   false),
  ('Upright Row',                'shoulders', 'barbell',    false),
  -- Arms
  ('Barbell Curl',               'arms',      'barbell',    false),
  ('Dumbbell Curl',              'arms',      'dumbbell',   false),
  ('Hammer Curl',                'arms',      'dumbbell',   false),
  ('Preacher Curl',              'arms',      'machine',    false),
  ('Cable Triceps Pushdown',     'arms',      'cable',      false),
  ('Skull Crusher',              'arms',      'barbell',    false),
  ('Overhead Triceps Extension', 'arms',      'cable',      false),
  ('Dip',                        'arms',      'bodyweight', false),
  -- Core
  ('Plank',                      'core',      'bodyweight', false),
  ('Hanging Leg Raise',          'core',      'bodyweight', false),
  ('Cable Crunch',               'core',      'cable',      false),
  ('Ab Wheel Rollout',           'core',      'bodyweight', false);
