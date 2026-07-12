# fitalicious — Build Status & Handoff

_Last updated: July 12, 2026. Companion to `brief.md` (the original spec — read that first for the product vision and data model)._

## Where the build stands

Milestones from the brief's build sequencing:

| Milestone | Status |
|---|---|
| 1. Auth spike | ✅ Done — email/password + Sign in with Apple + Google OAuth, session persists |
| 2. Water (pattern-prover) | ✅ Done — full offline-first loop verified against Supabase |
| 3. Food logging | ✅ Done — search (OFF + USDA-ready), barcode scan, quick add, saved meals, targets |
| 4. Workouts | ✅ Done — programs/days/exercises, live sessions, rest timer, PRs, history |
| 5. Body tracking | ⬜ Next up — weight log + Swift Charts trend, measurements, progress photos (first Supabase Storage use) |
| 6. Sleep / Mood / Steps / Supplements | ⬜ Not started (fills out the Body tab) |
| 7. HealthKit sync | ⬜ Not started (steps + sleep in, workout write-back out) |
| 8. Family / social | ⬜ Not started (schema + RLS already live) |

Also done, outside the numbered list: design system ("Iron & Chalk"), 5-tab app shell, Today dashboard with live Water/Food/Workout cards.

## Architecture (the pattern every domain follows)

Each domain = SwiftData models + a `*Store` + wire-format `*Record` structs:

```
UI  ←reads─  SwiftData (source of truth for display; renders offline/instantly)
UI  ─writes→ SwiftData rows flagged syncState: pendingUpsert / pendingDelete
sync():      push pending (FK-safe order) → pull + reconcile → refresh
```

- Remote rows only overwrite local rows whose `syncState == .synced` — offline edits always win until pushed. Failed pushes stay pending; every sync retries.
- Pulls are windowed (30d food/water logs, 90d workout sessions — also the PR lookback), catalogs pull in full.
- Stores are `@Observable @MainActor`, created in `MainTabView` (they need user id + model context), injected via `.environment()`. Sync runs on launch, foreground, every mutation, pull-to-refresh.
- Reference: `Services/WaterStore.swift` is the simplest example; `FoodStore` adds the shared-catalog wrinkle (external foods upsert with `ignoreDuplicates` on `(source, external_id)`, then remap local UUIDs to the canonical remote row); `WorkoutStore` adds FK-ordered pushes.

Key conventions:
- Client-generated UUID PKs everywhere (offline-first requirement)
- Units: stored metric (ml, kg), displayed imperial (oz, lb) — conversion only at display/entry. `WaterStore.oz/ml`, `WorkoutStore.lb/kg/formatLb`
- DTOs use explicit snake_case `CodingKeys` (supabase-swift does NOT convert case)
- `nutrition_targets.effective_date` travels as a `"yyyy-MM-dd"` String (Postgres `date` column vs timestamp decoder ambiguity)

## Design system ("Iron & Chalk")

- `DesignSystem/` — all tokens and primitives. Dark-first; light mode works but hasn't had a polish pass (open item).
- Colors as asset-catalog sets (Xcode auto-generates `Color.coal` etc.): coal (bg), plate (surface), chalk (text), ash (secondary), ember (primary accent / protein), steel (water / carbs), brass (success/PR/calories). `Color.hairline` for borders.
- Type: Barlow Condensed (vendored in `Resources/Fonts/`, registered in `Info.plist`) for numerals/display via `DSFont`; system SF for body. All custom fonts scale `relativeTo:` text styles.
- Spacing 4/8/12/16/24/32/48 (`Spacing`), radii 8/12/16 (`Radius`).
- Primitives: `DSCard`, `.dsPrimary`/`.dsGhost` buttons, `StatBlock`, `DSLabeledField`, `SheetScaffold`, and the signature `LoadedBar` (plates loading onto a barbell sleeve; collar turns brass at goal; runs in reverse as the rest timer).
- Never hardcode colors/spacing in views — tokens only.

## Infrastructure

- **Supabase project**: ref `vzrghyqfyxpdfenruomr` (us-west-2), linked to this repo. Client credentials live in `fitalicious/Services/Secrets.swift` (gitignored — copy `Secrets.swift.example` on a fresh clone). Uses the `sb_publishable_` key style.
- **Migrations**: `supabase/migrations/` — `20260711000001_initial_schema.sql` (all tables, RLS pattern, profile-creation trigger, security-definer helpers) and `20260712000001_seed_exercises.sql` (47-exercise catalog). Apply with `supabase db push`; check with `supabase migration list`.
- **Supabase CLI quirk**: installed manually at `/opt/homebrew/bin/` as TWO binaries (`supabase` shim + `supabase-go`) because Homebrew fails on outdated Command Line Tools. Related: `xcode-select` points at CLT, so CLI builds need `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild ...` (or fix once with `sudo xcode-select -s /Applications/Xcode.app`).
- **Auth providers** (configured via management API, not dashboard):
  - Email/password, confirmation OFF (`mailer_autoconfirm: true`) — re-enable before inviting family
  - Apple: native `signInWithIdToken`, client id `io.fitalicious`, entitlement in `fitalicious/fitalicious.entitlements`
  - Google: web-application OAuth client (Google Cloud project owned by shaan.hurley25@gmail.com, consent screen in Testing mode — family members must be added as test users). Browser-sheet flow, redirect `fitalicious://auth-callback` (allow-listed). PKCE gotcha: never start two OAuth flows concurrently — buttons guard against re-entry.
- **Food search**: Open Food Facts needs no key (uses `us.` subdomain + `lc=en` + `product_name_en` for US/English results; 503s on bursts → client retries once, type-ahead debounced 500ms/3-char min). USDA activates by setting `Secrets.usdaAPIKey` (free key: https://api.data.gov/signup).
- **Xcode project**: synchronized folder groups — files created on disk appear automatically; `Info.plist` has a membership exception in the pbxproj (don't remove it, "multiple commands produce" returns). `GENERATE_INFOPLIST_FILE=YES` merges with the real `Info.plist` (fonts + camera permission).

## Open items / parked

- **Light mode polish pass** — works, not authored
- **USDA key** — slot ready in Secrets, not yet obtained
- **Email confirmation** — re-enable + deep-link handling before family onboarding
- **Rest-timer background notification** — with the UserNotifications milestone
- **Workout niceties deferred**: exercise reordering in a day, in-place set editing, PR history beyond the 90-day local window
- **Meal builder from scratch** — meals are currently created via "⋯ → Save as meal" on a logged slot (deliberate scope cut)
- **Google consent screen** stays in Testing mode until family joins (add them as test users, or verify the app)
- Google OAuth client secret passed through a chat session once — rotate in Google Cloud Console if it ever matters

## Verification habits (keep doing these)

- Build after each step: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project fitalicious.xcodeproj -scheme fitalicious -destination 'generic/platform=iOS Simulator' build`
- After each domain: exercise the UI, then verify rows landed in Supabase (service-role REST queries against the affected tables)
- Force-quit + relaunch test (local cache renders instantly) and airplane-mode test (writes queue, push on foreground) per domain

## Next session: Body tracking (milestone 5)

Follow the established pattern: `BodyModels.swift` (BodyLog, BodyMeasurement, ProgressPhoto) + `BodyRecords.swift` + `BodyStore` + replace the `BodyView` placeholder. New ground to break:
- First **Swift Charts** use (weight trend line — brief specifies Swift Charts)
- First **Supabase Storage** use (progress photos → private bucket + storage RLS policies; bucket not yet created — needs a migration or storage API call, plus photo picker/camera, thumbnail caching)
- Weight stored kg (column is literally `weight_kg`), displayed lb, same conversion helpers
- Wellness sub-domains (sleep/mood/steps/supplements) come after body tracking, inside the same Body tab
