-- fitalicious initial schema
-- Implements the full data model from docs/brief.md: identity/family, food & nutrition,
-- workouts, water, body tracking, sleep/mood/steps/supplements, and social/engagement.
--
-- RLS pattern (from the brief): every table with user_id is default-deny; the owner has
-- full access to their own rows, and another user gets SELECT only when the owner has a
-- sharing_preferences row with visibility = 'family_shared' for that data_type AND both
-- users have an approved membership in the same family.

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
create type family_role as enum ('admin', 'member');
create type member_status as enum ('pending', 'approved');
create type shared_data_type as enum ('workouts', 'nutrition', 'water', 'weight', 'sleep', 'mood', 'steps');
create type sharing_visibility as enum ('private', 'family_shared');
create type food_source as enum ('usda', 'openfoodfacts', 'custom');
create type meal_slot as enum ('breakfast', 'lunch', 'dinner', 'snack');
create type step_source as enum ('manual', 'healthkit');

-- ---------------------------------------------------------------------------
-- Identity & Family
-- ---------------------------------------------------------------------------
create table public.users (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null,
  email text not null,
  avatar_url text,
  created_at timestamptz not null default now()
);

create table public.families (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid not null references public.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.family_members (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  role family_role not null default 'member',
  status member_status not null default 'pending',
  joined_at timestamptz not null default now(),
  unique (family_id, user_id)
);

create table public.sharing_preferences (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  family_id uuid not null references public.families (id) on delete cascade,
  data_type shared_data_type not null,
  visibility sharing_visibility not null default 'private',
  updated_at timestamptz not null default now(),
  unique (user_id, family_id, data_type)
);

-- Auto-create a public.users profile row when someone signs up through Supabase Auth.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.users (id, email, display_name)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'display_name', split_part(new.email, '@', 1))
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- RLS helper functions
-- SECURITY DEFINER so policies can consult family_members / sharing_preferences
-- without recursing into those tables' own RLS policies.
-- ---------------------------------------------------------------------------

-- True when the current user and `other` both have an approved membership in
-- at least one common family.
create or replace function public.shares_approved_family_with(other uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from family_members me
    join family_members them on them.family_id = me.family_id
    where me.user_id = auth.uid() and me.status = 'approved'
      and them.user_id = other and them.status = 'approved'
  );
$$;

-- True when `owner` has opted to share `dtype` with a family that the current
-- user is an approved member of (and the owner's membership is approved too).
create or replace function public.can_view_shared(owner uuid, dtype shared_data_type)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from sharing_preferences sp
    join family_members fm_owner
      on fm_owner.family_id = sp.family_id
     and fm_owner.user_id = sp.user_id
     and fm_owner.status = 'approved'
    join family_members fm_viewer
      on fm_viewer.family_id = sp.family_id
     and fm_viewer.user_id = auth.uid()
     and fm_viewer.status = 'approved'
    where sp.user_id = owner
      and sp.data_type = dtype
      and sp.visibility = 'family_shared'
  );
$$;

-- True when the current user is an approved member of `fam`.
create or replace function public.is_family_member(fam uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from family_members
    where family_id = fam and user_id = auth.uid() and status = 'approved'
  );
$$;

-- True when the current user is an approved admin of `fam`.
create or replace function public.is_family_admin(fam uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from family_members
    where family_id = fam and user_id = auth.uid()
      and status = 'approved' and role = 'admin'
  );
$$;

-- ---------------------------------------------------------------------------
-- Food & Nutrition
-- ---------------------------------------------------------------------------
create table public.foods (
  id uuid primary key default gen_random_uuid(),
  source food_source not null,
  external_id text,
  name text not null,
  brand text,
  barcode text,
  calories_per_100g numeric not null default 0,
  protein_per_100g numeric not null default 0,
  carbs_per_100g numeric not null default 0,
  fat_per_100g numeric not null default 0,
  micronutrients jsonb,
  created_by uuid references public.users (id) on delete set null,
  unique (source, external_id)
);

create index foods_barcode_idx on public.foods (barcode) where barcode is not null;

create table public.meals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

create table public.meal_items (
  id uuid primary key default gen_random_uuid(),
  meal_id uuid not null references public.meals (id) on delete cascade,
  food_id uuid not null references public.foods (id) on delete cascade,
  quantity_grams numeric not null check (quantity_grams > 0)
);

create table public.food_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  food_id uuid references public.foods (id) on delete set null,
  meal_id uuid references public.meals (id) on delete set null,
  quantity_grams numeric check (quantity_grams > 0),
  quick_add_calories numeric,
  quick_add_protein numeric,
  quick_add_carbs numeric,
  quick_add_fat numeric,
  logged_at timestamptz not null default now(),
  meal_slot meal_slot not null
);

create index food_logs_user_logged_idx on public.food_logs (user_id, logged_at desc);

create table public.nutrition_targets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  calories numeric not null,
  protein_g numeric not null,
  carbs_g numeric not null,
  fat_g numeric not null,
  is_auto_calculated boolean not null default false,
  effective_date date not null,
  unique (user_id, effective_date)
);

-- ---------------------------------------------------------------------------
-- Workouts
-- ---------------------------------------------------------------------------
create table public.exercises (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  muscle_group text,
  equipment text,
  is_custom boolean not null default false,
  created_by uuid references public.users (id) on delete set null
);

create table public.programs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

create table public.program_days (
  id uuid primary key default gen_random_uuid(),
  program_id uuid not null references public.programs (id) on delete cascade,
  day_label text not null,
  order_index int not null
);

create table public.program_day_exercises (
  id uuid primary key default gen_random_uuid(),
  program_day_id uuid not null references public.program_days (id) on delete cascade,
  exercise_id uuid not null references public.exercises (id) on delete cascade,
  target_sets int not null,
  target_reps int not null,
  order_index int not null
);

create table public.workout_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  program_day_id uuid references public.program_days (id) on delete set null,
  started_at timestamptz not null default now(),
  ended_at timestamptz
);

create index workout_sessions_user_started_idx on public.workout_sessions (user_id, started_at desc);

create table public.workout_sets (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.workout_sessions (id) on delete cascade,
  exercise_id uuid not null references public.exercises (id) on delete cascade,
  set_number int not null,
  weight numeric,
  reps int,
  rpe numeric check (rpe between 1 and 10),
  notes text,
  rest_seconds int
);

create index workout_sets_session_idx on public.workout_sets (session_id);

-- ---------------------------------------------------------------------------
-- Water
-- ---------------------------------------------------------------------------
create table public.water_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  amount_ml int not null check (amount_ml > 0),
  container_preset text,
  logged_at timestamptz not null default now()
);

create index water_logs_user_logged_idx on public.water_logs (user_id, logged_at desc);

create table public.water_containers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  name text not null,
  amount_ml int not null check (amount_ml > 0)
);

create table public.water_targets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  daily_goal_ml int not null check (daily_goal_ml > 0),
  unique (user_id)
);

-- ---------------------------------------------------------------------------
-- Body Tracking
-- ---------------------------------------------------------------------------
create table public.body_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  weight_kg numeric not null check (weight_kg > 0),
  logged_at timestamptz not null default now()
);

create index body_logs_user_logged_idx on public.body_logs (user_id, logged_at desc);

create table public.body_measurements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  measurement_type text not null,
  value_cm numeric not null check (value_cm > 0),
  logged_at timestamptz not null default now()
);

create table public.progress_photos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  storage_path text not null,
  logged_at timestamptz not null default now(),
  notes text
);

-- ---------------------------------------------------------------------------
-- Sleep, Mood, Steps, Supplements
-- ---------------------------------------------------------------------------
create table public.sleep_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  sleep_start timestamptz not null,
  sleep_end timestamptz not null,
  quality_rating int check (quality_rating between 1 and 5),
  check (sleep_end > sleep_start)
);

create index sleep_logs_user_idx on public.sleep_logs (user_id, sleep_start desc);

create table public.mood_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  logged_at timestamptz not null default now(),
  mood_rating int not null check (mood_rating between 1 and 5),
  energy_rating int not null check (energy_rating between 1 and 5),
  notes text
);

create table public.step_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  date date not null,
  steps int not null check (steps >= 0),
  source step_source not null default 'manual',
  unique (user_id, date, source)
);

create table public.supplement_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  supplement_name text not null,
  dosage text,
  logged_at timestamptz not null default now(),
  taken boolean not null default true
);

-- ---------------------------------------------------------------------------
-- Social / Engagement (schema now, features later)
-- ---------------------------------------------------------------------------
create table public.streaks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  streak_type text not null,
  current_count int not null default 0,
  longest_count int not null default 0,
  last_logged_date date,
  unique (user_id, streak_type)
);

create table public.leaderboard_snapshots (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  metric text not null,
  user_id uuid not null references public.users (id) on delete cascade,
  value numeric not null,
  period text not null
);

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------

-- users: self full access; family co-members can see profile basics.
alter table public.users enable row level security;
create policy "users self" on public.users
  for all using (auth.uid() = id) with check (auth.uid() = id);
create policy "users family read" on public.users
  for select using (public.shares_approved_family_with(id));

-- families: approved members can read; any signed-in user can create (must set
-- themselves as creator); admins can update/delete.
alter table public.families enable row level security;
create policy "families member read" on public.families
  for select using (public.is_family_member(id) or created_by = auth.uid());
create policy "families create" on public.families
  for insert with check (created_by = auth.uid());
create policy "families admin update" on public.families
  for update using (public.is_family_admin(id));
create policy "families admin delete" on public.families
  for delete using (public.is_family_admin(id));

-- family_members: see your own memberships and those of families you belong to;
-- request to join (pending, as yourself); admins manage status/roles; leave freely.
alter table public.family_members enable row level security;
create policy "family_members read" on public.family_members
  for select using (user_id = auth.uid() or public.is_family_member(family_id));
create policy "family_members request join" on public.family_members
  for insert with check (user_id = auth.uid() and status = 'pending' and role = 'member');
create policy "family_members admin manage" on public.family_members
  for update using (public.is_family_admin(family_id));
create policy "family_members leave" on public.family_members
  for delete using (user_id = auth.uid() or public.is_family_admin(family_id));

-- sharing_preferences: owner only (readers never query it directly; the
-- can_view_shared() helper runs as SECURITY DEFINER).
alter table public.sharing_preferences enable row level security;
create policy "sharing_preferences own" on public.sharing_preferences
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- foods / exercises: shared catalogs. Anyone signed in can read; users can add
-- entries attributed to themselves and manage only what they created.
alter table public.foods enable row level security;
create policy "foods read" on public.foods
  for select using (auth.uid() is not null);
create policy "foods insert" on public.foods
  for insert with check (created_by = auth.uid());
create policy "foods update own" on public.foods
  for update using (created_by = auth.uid());
create policy "foods delete own" on public.foods
  for delete using (created_by = auth.uid());

alter table public.exercises enable row level security;
create policy "exercises read" on public.exercises
  for select using (auth.uid() is not null);
create policy "exercises insert" on public.exercises
  for insert with check (created_by = auth.uid() and is_custom = true);
create policy "exercises update own" on public.exercises
  for update using (created_by = auth.uid());
create policy "exercises delete own" on public.exercises
  for delete using (created_by = auth.uid());

-- Owner-full-access + optional family read, per data_type.
-- (do-block generates the two standard policies for each table)
do $$
declare
  t record;
begin
  for t in
    select * from (values
      ('meals',              null),
      ('meal_items',         null),          -- handled separately below (no user_id)
      ('food_logs',          'nutrition'),
      ('nutrition_targets',  null),
      ('programs',           null),
      ('workout_sessions',   'workouts'),
      ('water_logs',         'water'),
      ('water_containers',   null),
      ('water_targets',      'water'),
      ('body_logs',          'weight'),
      ('body_measurements',  'weight'),
      ('progress_photos',    null),          -- photos stay private regardless of sharing
      ('sleep_logs',         'sleep'),
      ('mood_logs',          'mood'),
      ('step_logs',          'steps'),
      ('supplement_logs',    null),
      ('streaks',            null)
    ) as v(table_name, dtype)
    where table_name <> 'meal_items'
  loop
    execute format('alter table public.%I enable row level security', t.table_name);
    execute format(
      'create policy %I on public.%I for all using (user_id = auth.uid()) with check (user_id = auth.uid())',
      t.table_name || ' own', t.table_name
    );
    if t.dtype is not null then
      execute format(
        'create policy %I on public.%I for select using (public.can_view_shared(user_id, %L::shared_data_type))',
        t.table_name || ' family read', t.table_name, t.dtype
      );
    end if;
  end loop;
end $$;

-- meal_items: access follows the parent meal.
alter table public.meal_items enable row level security;
create policy "meal_items via meal" on public.meal_items
  for all using (
    exists (select 1 from public.meals m where m.id = meal_id and m.user_id = auth.uid())
  ) with check (
    exists (select 1 from public.meals m where m.id = meal_id and m.user_id = auth.uid())
  );

-- program_days / program_day_exercises: access follows the parent program.
alter table public.program_days enable row level security;
create policy "program_days via program" on public.program_days
  for all using (
    exists (select 1 from public.programs p where p.id = program_id and p.user_id = auth.uid())
  ) with check (
    exists (select 1 from public.programs p where p.id = program_id and p.user_id = auth.uid())
  );

alter table public.program_day_exercises enable row level security;
create policy "program_day_exercises via program" on public.program_day_exercises
  for all using (
    exists (
      select 1 from public.program_days pd
      join public.programs p on p.id = pd.program_id
      where pd.id = program_day_id and p.user_id = auth.uid()
    )
  ) with check (
    exists (
      select 1 from public.program_days pd
      join public.programs p on p.id = pd.program_id
      where pd.id = program_day_id and p.user_id = auth.uid()
    )
  );

-- workout_sets: access follows the parent session (owner writes; family read
-- rides on the session owner's 'workouts' sharing preference).
alter table public.workout_sets enable row level security;
create policy "workout_sets via session" on public.workout_sets
  for all using (
    exists (select 1 from public.workout_sessions s where s.id = session_id and s.user_id = auth.uid())
  ) with check (
    exists (select 1 from public.workout_sessions s where s.id = session_id and s.user_id = auth.uid())
  );
create policy "workout_sets family read" on public.workout_sets
  for select using (
    exists (
      select 1 from public.workout_sessions s
      where s.id = session_id and public.can_view_shared(s.user_id, 'workouts')
    )
  );

-- leaderboard_snapshots: family members read; writes are server-side only
-- (no client insert/update/delete policies).
alter table public.leaderboard_snapshots enable row level security;
create policy "leaderboard read" on public.leaderboard_snapshots
  for select using (public.is_family_member(family_id));
