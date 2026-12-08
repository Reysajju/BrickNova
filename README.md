# BrickNova 🧱💥

Auto-difficulty brick-breaker for Android + iOS, built with **Flutter**.
No level and no difficulty value is hand-authored — the game generates
levels, estimates each player's skill, and picks the next level so the
player wins about 70–80% of the time. Difficulty adaptation is never
used to force a purchase or an ad.

- **Engine:** pure Dart (`engine/`), headless-testable, zero Flutter
  imports — the same code runs the game and the calibration bots.
- **App:** Flutter (`lib/`), one codebase → Android APK/AAB and iOS.
- **Levels:** procedural generation from seed + family (9 patterns,
  5 families), validated (budget, reachability, safety margin) and
  bot-calibrated into a pool of ~2,400 levels (`assets/level_pool.json`).
- **Bonuses:** Wide paddle, Slow ball, Multi ball, Fireball (pierce),
  +1 Life, Magnet, Laser, **Hard Floor** (energy barrier), and a rare
  **Jackpot** (2–3 effects at once). Special bricks: explosive, steel,
  regen.
- **Retention:** daily login ladder (7 days), date-seeded daily challenge
  (same level for all players), win streaks, local leaderboard.
- **Juice:** combo pitch ladder, hit-stop, screen shake, particles,
  slow-mo drama on the final bricks, stars + score count-up + confetti.

## Quick start

```bash
git clone https://github.com/Reysajju/bricknova
cd bricknova
dart run tool/setup_assets.dart   # one-time bootstrap (~20 s)
flutter pub get
flutter run            # device / emulator
```

Nothing binary is committed - `tool/setup_assets.dart` rebuilds it all
(deterministic, verified against `assets_b64/manifest.json`): the pixel
font is unpacked from `assets_b64/`, the ~2,400-level pool is regenerated
by the real bot simulator (`engine/tool/gen_pool.dart`, ~10 s), the 13
SFX and all launcher icons are synthesized from code, and the gradle
wrapper jar is fetched from the official gradle/gradle repo (pinned
CRC). Setup needs internet - same as `flutter pub get`.

Requirements: Flutter 3.27+ (tested with 3.50.2 / Dart 3.14). Android
toolchain for Android, macOS + Xcode for iOS (see below).

## Building

**Android (Play Store):**

```bash
flutter build appbundle --release   # AAB for Play Console
```

Create a signing keystore and configure `android/key.properties`
(see `android/app/build.gradle.kts`), or use Play App Signing.

**iOS (App Store) — needs a Mac with Xcode:**

```bash
flutter build ipa --release
```

No iOS-specific code exists — the entire game is shared Dart. Open
`ios/Runner.xcworkspace` in Xcode to set your team/bundle id.
The `ios/` folder is not committed (it is the standard Flutter
template) - generate it on demand, then set `GADApplicationIdentifier`
in `ios/Runner/Info.plist` (AdMob section below):

```bash
flutter create --platforms=ios --org com.novaworks .
flutter build ipa --release
```

## Firebase + AdMob setup (wired, safe defaults)

Everything degrades gracefully: without the config files below, the game
runs 100% offline — analytics are dropped, ads are skipped, nothing
crashes. To enable them:

1. **Firebase:** create a project at console.firebase.google.com, add an
   Android app (package `com.novaworks.bricknova`) and an iOS app.
   Download `google-services.json` → `android/app/`, and
   `GoogleService-Info.plist` → `ios/Runner/`.
2. Uncomment the google-services gradle plugin in
   `android/settings.gradle.kts` + `android/app/build.gradle.kts`
   (search for `google-services`).
3. **AdMob:** replace the TEST ids with your own:
   - `android/app/src/main/AndroidManifest.xml` — `APPLICATION_ID`
   - `ios/Runner/Info.plist` — `GADApplicationIdentifier`
   - `lib/services/ads_service.dart` — `_interstitialId`, `_rewardedId`
4. Fill the Data Safety form + add your privacy-policy URL
   (`lib/ui/settings_screen.dart`).

**Ad policy (enforced in `AdsService`):** interstitials only after a
win, never before level 5, max 1 per 4 levels, ≥90 s apart; rewarded ads
only when the player chooses "EXTRA BALL"; no accidental taps.

## Remote Config keys

All tuning constants live in `RemoteConfigData`
(`engine/lib/src/remote_config.dart`) with safe hardcoded defaults:

| Key | Default | Meaning |
|---|---|---|
| `target_p` | `[0.85, 0.80, 0.70, 0.55, 0.90]` | pacing cycle: target win rate per slot (repeats every 5 levels; slot 4 = boss, slot 5 = relief) |
| `k_factor` | `[48, 24, 16]` | skill update K: first 10 levels / next 30 / floor |
| `churn_rescue_p` | `0.92` | target win rate after 2 losses in a row (invisible rescue + free starter power-up + +1 life) |
| `interstitial_every_n_levels` | `4` | max interstitial frequency |
| `interstitial_min_gap_s` | `90` | minimum seconds between interstitials |
| `interstitial_first_level` | `5` | no interstitials before this level |
| `assist_clamps.ball_speed` | `[0.90, 1.15]` | invisible live-assist clamps |
| `assist_clamps.paddle_width` | `[0.90, 1.20]` | (struggling → +10% paddle, −5% speed, |
| `assist_clamps.powerup_rate` | `[0.70, 1.60]` |  +25% power-ups; dominating → reverse) |
| `lives` | `[3, 4]` | lives clamp for assist |
| `effects_level` | `full` | `reduced` on low-end phones (also a Settings toggle) |
| `bandit_arms` | `[0.65, 0.75, 0.85]` | A/B arms for overall win-rate target (epsilon-greedy, spec 13.1) |

Telemetry events (Firebase Analytics): `level_start` (level_number,
family, seed, L, S, p_expected, knobs), `level_end` (result, lives_left,
clear_fraction, duration_s, paddle_misses, combo_max),
`churn_rescue_triggered`, `powerup_collected`, `ad_shown`,
`session_start/end`.

## How auto-difficulty works

1. **Generation:** `LevelGenerator.generate(family, seed)` — pure
   function; same seed ⇒ same level, on every device. 9 shape recipes,
   horizontal mirror symmetry, density controller per family.
2. **Validation:** brick budget, paddle safety margin, family HP range,
   flood-fill reachability; rejection sampling until valid.
3. **Rating:** each level gets an Elo-like rating `L` from a bot playing
   the REAL engine (medium bot, S_ref 1000) plus a least-squares fit of
   raw difficulty features for pool-wide coverage.
4. **Player skill:** hidden rating `S` (start 1000), updated with
   partial-credit results (win ⇒ 0.7–1.0, loss ⇒ 0.3 × clear fraction).
5. **Selection:** pacing cycle sets target win probability per slot,
   converted to `L_target = S − 400·log10(p/(1−p))`; nearest pool level
   wins, with variety constraints (no family 3× in a row, no seed
   repeats, palette rotation).
6. **Rescue + assist:** invisible knobs (ball speed, paddle width,
   power-up rate, lives) adjust within clamps, max ~10% per level.
   Mercy drop on the last life at ≥85% cleared (once per level).

## Bot simulator / pool regeneration

```bash
cd engine
dart pub get
dart tool/gen_pool.dart     # regenerates level_pool.json + bot_sim_report.md
dart test                   # 26 engine tests
```

The last run's numbers: pool of **2,398 levels**, rating L 600–1848
(median 844); family win rates for weak/medium/strong bots; virtual
player simulation through the real selector — see
`engine/bot_sim_report.md` (QA: medium player 68–73% win rate, in the
target band; weak player pulled up by churn rescue from 47%→32% band and
real humans are much better than the worst-case weak bot; strongest
players climb to the pool ceiling — ship telemetry-based rating updates
and more hard levels later).

Design notes (tuned by the sim): destroyed bricks cannot bounce the
ball (it plows through what it destroys — fast, juicy clears; steel and
multi-hp bricks still bounce it), and a level is won at 96% cleared to
avoid endgame crawling on dense levels (remaining bricks sweep away).

## Testing

```bash
cd engine && dart test        # 26 engine tests (physics, Elo math, generator, selector, bots)
cd .. && flutter test         # 9 app tests (session, ad policy, UI smoke, goldens)
flutter analyze               # 0 errors / 0 warnings
```

Golden screenshots are not shipped: `test/capture_test.dart` skips
itself when `test/goldens/` is absent; regenerate locally with
`flutter test --update-goldens` if you want them.

## Project layout

```
bricknova/
├── engine/                  # pure Dart game core (no Flutter)
│   ├── lib/src/             # world, grid, powerups, generator, validator,
│   │                        # skill, rating, selector, live assist, bandit,
│   │                        # bot, rewards, telemetry, remote config
│   ├── tool/gen_pool.dart   # bot sim: calibrates ratings, writes the pool
│   ├── tool/make_sfx.dart   # (app-level SFX live in ../tool)
│   └── test/                # 26 engine tests
├── lib/                     # Flutter app
│   ├── game/                # GameSession (difficulty stack bridge), FX, settings
│   ├── services/            # storage, ads (policy), analytics, sfx
│   └── ui/                  # home, game screen, painter, settings, leaderboard, theme
├── assets/                  # restored by setup: level pool, 13 SFX, font (OFL)
├── assets_b64/              # packed font (gzip+base64, text-safe)
├── tool/make_sfx.dart       # regenerates the retro SFX set
├── tool/setup_assets.dart   # one-time bootstrap after clone
├── android/                 # Android platform project (ready to build)
├── ios/                     # not committed - flutter create --platforms=ios .
└── test/                    # app tests
```

All branding (name, icon, palette, families, SFX) is original. The pixel
font is Press Start 2P (SIL Open Font License).
