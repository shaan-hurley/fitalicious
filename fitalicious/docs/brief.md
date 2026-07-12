# fitalicious — Build Brief

## Context

This is "fitalicious," a personal fitness tracking app for iOS, built for one user first (me) with the intent to later invite family members. It covers food/nutrition, workouts, water, body metrics, sleep, mood, steps, and supplements in a single app. I have some Swift experience — I'm not a total beginner, so don't over-explain basic Swift/SwiftUI syntax, but do explain architectural decisions and anything Supabase/HealthKit-specific.

## Tech stack (decided, do not deviate without discussion)

- **Client:** Swift + SwiftUI, iOS only (no Android/cross-platform needed — all target users have iPhones)
- **Local persistence:** SwiftData, used as an offline-first cache/queue that syncs to Supabase
- **Backend:** Supabase (Postgres + Auth + Storage + Realtime), accessed via the `supabase-swift` package
- **Health integration:** HealthKit — steps and sleep should auto-sync from HealthKit with manual entry as a fallback/override; completed workouts should optionally write back to HealthKit
- **Charts:** Swift Charts (native, first-party)
- **Barcode scanning:** AVFoundation (native), for food logging via Open Food Facts
- **Notifications:** UserNotifications framework (APNs), for reminders and streak alerts
- **Future/deferred:** Watch companion app, WidgetKit/Live Activities (lock-screen rest timer, streak widget) — architect with these in mind but don't build yet

## Data model

The backend schema (Postgres, via Supabase) is already designed. Full entity list below — implement Supabase migrations for these tables, then mirror the subset needed for offline caching as SwiftData models.

### Identity & Family
- `users` — id (uuid, from Supabase Auth), display_name, email, avatar_url, created_at
- `families` — id, name, created_by, created_at
- `family_members` — id, family_id, user_id, role (admin/member), status (pending/approved), joined_at
- `sharing_preferences` — id, user_id, family_id, data_type (workouts/nutrition/water/weight/sleep/mood/steps), visibility (private/family_shared), updated_at

### Food & Nutrition
- `foods` — id, source (usda/openfoodfacts/custom), external_id, name, brand, barcode, calories_per_100g, protein_per_100g, carbs_per_100g, fat_per_100g, micronutrients (jsonb), created_by
- `meals` — id, user_id, name, created_at (saved/reusable meal templates)
- `meal_items` — id, meal_id, food_id, quantity_grams
- `food_logs` — id, user_id, food_id (nullable), meal_id (nullable), quantity_grams (nullable), quick_add_calories/protein/carbs/fat (nullable), logged_at, meal_slot (breakfast/lunch/dinner/snack)
- `nutrition_targets` — id, user_id, calories, protein_g, carbs_g, fat_g, is_auto_calculated, effective_date

### Workouts
- `exercises` — id, name, muscle_group, equipment, is_custom, created_by
- `programs` — id, user_id, name, created_at
- `program_days` — id, program_id, day_label, order_index
- `program_day_exercises` — id, program_day_id, exercise_id, target_sets, target_reps, order_index
- `workout_sessions` — id, user_id, program_day_id (nullable — freeform if null), started_at, ended_at
- `workout_sets` — id, session_id, exercise_id, set_number, weight, reps, rpe (nullable), notes (nullable), rest_seconds (nullable)

### Water
- `water_logs` — id, user_id, amount_ml, container_preset (nullable), logged_at
- `water_containers` — id, user_id, name, amount_ml
- `water_targets` — id, user_id, daily_goal_ml

### Body Tracking
- `body_logs` — id, user_id, weight_kg, logged_at
- `body_measurements` — id, user_id, measurement_type, value_cm, logged_at
- `progress_photos` — id, user_id, storage_path, logged_at, notes (nullable)

### Sleep, Mood, Steps, Supplements
- `sleep_logs` — id, user_id, sleep_start, sleep_end, quality_rating (nullable)
- `mood_logs` — id, user_id, logged_at, mood_rating, energy_rating, notes (nullable)
- `step_logs` — id, user_id, date, steps, source (manual/healthkit)
- `supplement_logs` — id, user_id, supplement_name, dosage, logged_at, taken (bool)

### Social/Engagement (build schema now, features later)
- `streaks` — id, user_id, streak_type, current_count, longest_count, last_logged_date
- `leaderboard_snapshots` — family_id, metric, user_id, value, period

**RLS policy pattern:** every table with `user_id` — default-deny, user can always read/write their own rows; a second policy grants read access to another user's row only when a `sharing_preferences` entry exists with `visibility = family_shared` for that `data_type`, and both users share an `approved` row in the same `family_id` in `family_members`.

## Repo structure (already scaffolded)

```
fitalicious/
├── fitalicious.xcodeproj
├── fitalicious/
│   ├── Assets.xcassets/
│   ├── ContentView.swift
│   ├── fitaliciousApp.swift        # App entry point, root config
│   ├── Item.swift                  # default SwiftData template model — replace as real Models/ are added
│   ├── App/                        # (to be added) app-level config, root navigation
│   ├── Models/                      # (to be added) SwiftData models mirroring Supabase schema
│   ├── Views/                       # (to be added) grouped by domain: Food/, Workouts/, Water/, Body/, Wellness/, Family/
│   ├── ViewModels/                  # (to be added)
│   ├── Services/                    # (to be added) SupabaseClient wrapper, HealthKitManager, NotificationManager
│   ├── Networking/                  # (to be added) Supabase queries, USDA/Open Food Facts API calls
│   └── Resources/                   # (to be added)
├── fitaliciousTests/
│   └── fitaliciousTests.swift
├── fitaliciousUITests/
│   ├── fitaliciousUITests.swift
│   └── fitaliciousUITestsLaunchTests.swift
├── docs/
│   └── BRIEF.md                     # this file
└── README.md
```

Note: only `Assets.xcassets/`, `ContentView.swift`, `fitaliciousApp.swift`, and `Item.swift` exist so far — this is Xcode's default SwiftData template. `App/`, `Models/`, `Views/`, `ViewModels/`, `Services/`, and `Networking/` still need to be created as the build progresses. `Item.swift` and the placeholder logic in `ContentView.swift` (the `addItem`/`deleteItems` boilerplate) should be treated as scaffolding to replace, not preserved or built around.

## Build sequencing — start here, don't jump ahead

This is being built solo, with the developer actively learning SwiftUI architecture patterns alongside the build. Please build in this order and confirm each step works before moving to the next:

1. **Auth spike:** wire up Supabase Auth (email/password sign-up + login), confirm a session persists across app launches. No other features yet.
2. **Simplest possible logging loop:** build the Water tracking screen end-to-end (tap-to-add counter, custom container sizes, daily goal, write to Supabase, read back on next launch). This is intentionally the simplest domain — it's meant to establish the full pattern (SwiftData cache → Supabase sync → UI) before tackling anything more complex.
3. Once that pattern feels solid, move to Food logging (higher complexity: search + quick-add + saved meals).
4. Then Workouts (highest complexity: programs, sessions, sets, live timer/RPE).
5. Then Body tracking, then Sleep/Mood/Steps/Supplements, then HealthKit sync, then Family/social features last.

## Working style preferences

- Concise, direct explanations — skip restating basic Swift/SwiftUI syntax I'd already know
- When making an architectural decision (e.g. how to structure offline sync, how to model SwiftData relationships), explain the reasoning briefly, but don't over-explain
- Flag any point where the Supabase schema above seems wrong for a SwiftData/HealthKit-specific reason — I'd rather adjust the schema early than fight it later
- Ask before introducing new third-party dependencies beyond what's listed in the tech stack above
