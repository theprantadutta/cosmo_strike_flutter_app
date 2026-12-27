# Space Shooter Classic — Flutter App (formerly Cosmo Strike)

Players see **Space Shooter Classic**, a retro phone-LCD shooter; the owner's
selling point is nostalgia (Dec 2026, branch `redesign/space-shooter-classic`).
Package/bundle IDs, product IDs, saved IDs, API contracts, domains and class
names keep the old name on purpose: never rename them in bulk.

The game client: a space shoot-'em-up **mobile game** in Flutter/Dart
(a Flame game wrapped in a Flutter app shell). Talks to the .NET backend in
`../cosmo-strike-dotnet-api/`.

## ⚠️ Orientation: LANDSCAPE / HORIZONTAL ONLY
Cosmo Strike is played **horizontally**. The app is locked to landscape
(`landscapeLeft` / `landscapeRight`) at both the Flutter level (`main.dart`
`setPreferredOrientations`) and the Android Activity level (`AndroidManifest.xml`
`android:screenOrientation="sensorLandscape"`), and runs **fullscreen immersive**
(status/navigation bars hidden, `SystemUiMode.immersiveSticky`).

**Design and lay out every screen for a wide, short landscape viewport** —
centered max-width dialog cards for forms, two-region (left/right) layouts
for content, never tall portrait-stacked columns that overflow below the fold.

## ⚠️ Architecture: OFFLINE-FIRST, DRIFT IS THE SOURCE OF TRUTH
This is the most important rule in the app. **Never make a screen depend on a
live network call.** The flow is always: **UI → Drift (local SQLite) → background
sync → backend.**

- **Drift is the single source of truth.** All reads come from the local Drift
  database (`lib/data/database/app_database.dart`, DAOs in `lib/data/daos/`).
  The UI reads/watches Drift, never the API directly.
- **Writes are local-first + queued.** A user action writes to Drift immediately
  and enqueues an outbox item; `SyncEngine` (`lib/services/sync/sync_engine.dart`)
  pushes the outbox to the backend in prioritized batches with retry/backoff.
  The game stays fully playable offline; queued writes flush when connectivity
  returns (`connectivity_service.dart` / `core/network/network_info.dart`).
- **Pull from the backend EXACTLY ONCE — on first sign-in.** Server data is only
  downloaded to hydrate the local DB the very first time a user signs in on a
  device, via `SyncEngine.maybeRunFirstSignInPull()` (`FirstSignInResult`), with
  the blocking "restoring your data…" modal `SyncRestoreOverlay`. After that the
  device is `done` and **never bulk-pulls again** (only re-runs on a fresh
  reinstall / brand-new first sign-in). Do **not** add code that re-pulls server
  state on every login/launch — it would clobber authoritative local progress.
  Local progress is authoritative; the backend is a backup/leaderboard/validation
  store fed by the push outbox.
- The backend has a matching `Sync` feature (`SyncController` + per-domain Sync
  commands) that accepts the pushed batches — see the API's CLAUDE.md.

When adding a new piece of user state: add a Drift table/DAO, read it in the UI,
write-through to Drift, enqueue it for push in `SyncEngine`. Don't bolt on a
one-off API call.

## ⚠️ Onboarding: NO GATES, DEFERRED ASKS
A fresh install goes loading → **Home**, as the silent local guest
`UnifiedUserService` creates (no Firebase/backend until they sign in). Never
put sign-in, privacy, notifications or setup choices in front of the first run.
- `services/first_run_service.dart` (SharedPreferences, device-only): runs
  started; `hasCompletedOnboarding` after 3 — the gate for later asks.
- **Privacy**: notice strip on Home ("By playing you agree…"); starting a run
  records acceptance (`gameplay_screen` initState). Only players who accepted
  an OLDER version hit the blocking `PrivacyConsentScreen`
  (`PrivacyPolicy.needsReconsent`). Read-only `/privacy-policy` from Settings.
- **Home prompt queue** (`home_screen._runPromptQueue`, re-runs on return via
  `appRouteObserver`): Play update offer (Android, ends the queue) →
  walkthrough (first visit, ends the queue) → daily bonus → controls picker
  (once, after run 1) → game-mode picker
  (after run 1) → notification soft-ask (after onboarding). One at a time —
  never stack dialogs.
- **In-app updates** (Android only; `InAppUpdateService` + pure
  `UpdatePolicy`): one check per process, kicked off by Home after its first
  frame. Routine release → our `showPlayUpdateOfferDialog` ("Update now" =
  Play's immediate flow, which installs and restarts by itself; Later /
  outside tap / back / declining Play's screen = 24 h snooze). Urgent
  (`updatePriority` >= 4) → immediate flow unasked; flexible only when Play
  refuses immediate. Never offered before the install's first run (unless
  urgent). A finished flexible download installs at the next launch on Home
  while Home is on top, never on background/resume (ads and paused runs
  background the app; the install kills the process). Event `play_update`.
- **Notifications**: `NotificationService.initialize()` never shows the OS
  dialog; only `NotificationSoftAsk` → `requestPermissionFlow()` does.
  When the OS prompt is blocked, `NotificationSettingsOpener` (native
  channel in `MainActivity`) opens the app's notification settings (soft-ask
  and Settings → Notifications "Comms offline" row). Accountless pilots get
  ONE local comeback reminder ~20 h after leaving (`ComebackReminder`, quiet
  hours 22–09 skipped; armed at game over / on background, cancelled on
  resume; skipped with a backend session — the server reminder covers them).
- **Sign-in**: `DeferredSignInPrompt` on a new personal best after onboarding
  (≤3 asks, 3 days apart), plus Profile, all via `showAccountUpgradeSheet`
  (links Firebase-anonymous; signs in a local guest — is_new_user keeps local
  data).
- **⚠️ Purchases never require sign-in** (App Store guideline 5.1.1(v) — the
  first iOS submission was rejected for it). Every buy/restore path calls
  `AuthCubit.ensurePurchaseAccount()`, which silently gives a local guest a
  Firebase-anonymous account so the backend can verify the purchase. Never
  put the account sheet in front of a purchase.

## ⚠️ Identity: never drift back toward Snake Classic
3.1.1 was rejected under App Store guideline 4.3(a) (spam): the app was forked
from the developer's Snake Classic and still mirrored its catalog, modes,
achievements and copy. 3.2 rebranded everything — the source of truth is
`docs/rebrand/REBRAND_SPEC.md` (vocabulary, 35-product catalog, modes,
commendations, legacy-ID migrations), with the player-facing product names
updated in `docs/retro/PRODUCTS.md`. Use its vocabulary: Credits, All Access
(was Strike Command), Armory, Liveries / Exhausts / Backlights (was Sectors) /
Fleet Kits / Tactical Gear / Cup Passes, Frontline, Sector Cups, Daily Directives, Weekly Ops,
Commendations, Standings, Squadron. Never copy features, strings, IDs or
word lists from Snake Classic.
- Legacy IDs are migrated once on startup (`lib/services/rebrand/*`, wired at
  the end of `configureDependencies`) and parsed tolerantly everywhere
  (`GameMode.fromWire`, `LiveryType/ExhaustType.fromId`, `GameTheme.fromId`).
- The Store's Cup Passes tab hides `cup_ace_trio` / `cup_squadron` until the
  store returns them (`_TournamentEntryOffer.requiresStoreProduct`).

## Measurement: analytics, telemetry, test devices, ratings
- **Keep test devices out of the data.** Debug and DemoMode (autopilot /
  profiling) builds only get `LoggerAnalyticsClient` and never send
  telemetry (`AnalyticsGate`). **Mark every device you test release builds
  on as a test device:** Settings → About & Credits → tap the version chip
  **7 times** → toast "Test device: on (analytics off)" (same again turns it
  off; persisted in SharedPreferences). That sets user property
  `test_device=1`, switches Firebase Analytics collection off (re-applied
  every launch in `main.dart`), and sends backend telemetry with
  `is_test: true` (sticky server-side: the install leaves every retention
  number forever). `TestDevice` in `lib/services/analytics/test_device.dart`.
- **Events:** new ones go through `AnalyticsClient.trackEvent` with typed
  wrappers on `AnalyticsFacade` (don't add a method per client). Run
  context comes from `RunSession` (`lib/services/analytics/run_session.dart`),
  driven by one-line hooks in `gameplay_screen`: `game_over` gained
  `run_number` (lifetime, 1 = first run), `onboarding` (0/1) and
  `end_trigger` (`death`/`time`/`victory`); quits log `game_abandoned`
  (`end_trigger: quit`); `revive_offer` (`ad`/`coins`/`free`/`declined`/
  `timeout`/`skipped_onboarding`); `first_input` (install's first run);
  `push_opened` (`PushOpenTracker`, FCM + local incl. cold-start launches);
  `notification_permission` (`NotificationSettingsOpener.requestOrOpen(
  placement: ...)`); `next_goal_shown/tapped`. User properties
  `install_week` / `onboarding_done` (set from `FirstRunService`).
  **Register every new param in GA4** — list and descriptions:
  `docs/analytics/GA4_CUSTOM_DEFINITIONS.md`.
- **Backend telemetry** (`lib/services/telemetry/telemetry_service.dart`,
  contract in the API repo's `docs/TELEMETRY_CONTRACT.md`): one cumulative
  counter row per local day (sessions, runs started/finished, seconds
  played, max level) in SharedPreferences, POSTed to
  `/telemetry/heartbeat` with an install UUID (device-only, never reset on
  sign-out). A session = launch, or resume after ≥ 30 min in the background.
  Flushes on launch, background and reconnect; 400 drops, 413/429/5xx/
  network retry with backoff. Never blocks the UI.
- **Are players running out of levels?** Check at the start of every Cosmo
  session, and before planning new levels: in the API repo run
  `dotnet run retention-query.cs` and read "how far players get" (real installs
  only, guests included). `max_level` is the highest level *reached* on a day,
  not cleared. Tell the owner how many played, the furthest level, and who is
  within 7 levels of the end. Rule: no packs past level 24 unless someone passes
  level 20. Baseline 2026-12-25: 30 installs, 9 played, furthest level 4.
- **Ratings:** `ReviewService.maybeAskForReview(trigger)` is the only
  automatic prompt, fired by `RunSession` at a level clear (or a new best
  reached at a level clear) and at a campaign victory that isn't a new best.
  Gate (`ReviewGate`): onboarding done AND ≥ 6 runs started, ≤ once per 60
  days, never within 90 s of a full-screen ad, purchase sheet or lost ship
  (`ReviewService.noteInterruption`), never in DemoMode. Native in-app
  review API only — **never add a "Do you like the game?" pre-dialog**
  (filtering unhappy players violates Play policy).

## ⚠️ Startup: Home first, everything else behind it
- `main.dart` runs Firebase, DB + DI and `.env` side by side. Home opens on what
  is on the device: a returning player's cached profile
  (`canFastResume` in `unified_user_service.dart`), local stats and settings.
- Never await on the way to Home: the network (sign-in refresh, leaderboards,
  sync drain; `AppDataCache._preloadNetworkGroup` runs them behind Home), audio
  loading, or the ad SDK. Screens showing on-device data wait for
  `isLocalDataLoaded`, never `isFullyLoaded`.
- Offers that need a rewarded ad must listen to `AdService.rewardedReadiness`:
  the ad arrives after Home does.
- Interstitials only on "Fly again", never on the way Home; rewarded ads share
  their cool-down.

## Stack & conventions
- **State management:** `flutter_bloc` Cubits/Blocs in `lib/presentation/bloc/`
  plus some `provider`-based providers in `lib/providers/`.
- **Material is `package:material_ui`** (Flutter 3.50 split): import it, never
  `package:flutter/material.dart`. Every `MaterialApp` (incl. test harnesses)
  needs `localizationsDelegates: GlobalMaterialLocalizations.delegates` from
  material_ui or widgets throw "No MaterialLocalizations found";
  `MaterialUiCompatibilityBridge` in the router app's `builder` covers
  third-party packages still on flutter/material.
- **DI:** `get_it` — registrations in `lib/core/di/injection.dart` (`getIt<…>()`).
- **Routing:** `go_router` in `lib/router/app_router.dart` (`AppRoutes`, `context.push`).
- **Game:** Flame engine in `lib/game/` — gameplay LOGIC is off-limits for UI work
  (`cosmo_strike_game.dart`, state machine, `ValueNotifier`s); only colors
  (`cosmo_palette.dart`), component `render()` paint, and the Flutter HUD change.
- **Auth/users:** `unified_user_service.dart` (guest / anonymous / Google),
  Firebase Auth; guests can upgrade and keep local progress via the first-sign-in pull.

## Visual design: a phone LCD
Everything is printed in a few inks on one lit screen, like an old handset.
Targets: `../Space-Shooter-Classic-Screens/` (44 screens, two themes).

- **Palettes** (`lib/theme/lcd_palette.dart`): nine backlights, one per
  `GameTheme` wire ID (Handset and Afterburn, Graphite, High Contrast are free).
  They recolour the WHOLE app, menus and flight. Never write a hex colour in a
  widget: use `CsColors` / `LcdColor` tokens, which read the current palette
  when painted.
- **The game** draws at one texel per 4 units and `shaders/lcd.frag` snaps it to
  four inks, so soft alpha, blur and gradients do not show. Make shapes, not
  fades. Sprites come from `tools/retro/build_sprites.py`, sounds from
  `tools/retro/build_sounds.py`; edit the scripts, not the files.
- **Products must differ in shape, not colour**: liveries are hull patterns,
  exhausts are moving dots (`game/exhaust_art.dart`, drawn by the game and the
  Armory alike, see `widgets/pixel_previews.dart`).
  `test/product_preview_test.dart` fails when two look the same;
  `PRODUCT_PREVIEW=<folder>` saves a sheet of all of them.
- **Components**: `lib/ui/cs/`, import only `lib/ui/cs.dart`. `CsScaffold` →
  `CsSplit` is the standard screen; one `CsButton.primary` per screen. Pixel
  pictures: `CsPixelArt`, `CsEmblem`, `CsVoyage`, `CsFlight`, `CsSquad`,
  `CsPlanet`. Names with "prism" or colours like `mint` are leftovers that map
  to inks.
- **Responsive:** every size goes through `context.cs` (960×432 design frame,
  clamped 0.72–1.4) and `context.type`. Must look designed on 640×360 phones up
  to 13" iPads; side columns never scroll (`CsFitColumn`), lists may.
- Dialogs are centred `CsDialog`s; toasts via `showCsToast` / `RewardToast`.
- The hub (`screens/menu_screen.dart`, "Menu") opens from the ••• key on Home.

## Gameplay: choreographed sprite campaign
The Flame game is a level campaign (areas of 3 levels; 12 built in, 13+
downloaded) with modes as modifiers on top. Key pieces (all in `lib/game/`):
- **Choreographed levels**: each level is a `LevelScript` timeline
  (`levels/level_script.dart`: FormationEvent / DropEvent / SetPieceEvent /
  TelegraphEvent / BossEvent, RELATIVE delays, barrier events wait for a
  clear field) driven by `levels/script_runner.dart`. Formations
  (`levels/formation.dart` + `components/formation_unit.dart`) are the spawn
  unit — 9 shapes (stream/vWedge/serpentine/pincer/wallWithGap/columnDive/
  ambushRear/ringSpinner/escortConvoy); wiping one fast = bonus + orb.
  Levels 1-12 live in `levels/level_catalog.dart`.
- **Levels 13+ are level packs, not app code** (`levels/level_pack.dart` strict
  reader, `services/level_pack_service.dart` download, built by
  `tools/level_packs/`, see its README). One JSON per area with its art, served
  by the API from `wwwroot/public/level-packs/`; fetched 7 levels ahead, kept on
  the device, playable offline. Data only, never code (store policy). Ask
  `CampaignCatalog.totalLevels` / `LevelCatalog.count` for the number of levels,
  never write 12 or 24. Target 96 levels, but **none past 24 unless real
  players pass level 20** (`retention-query.cs` in the API repo, report "how
  far players get"). Deploy the API before an app release that expects packs.
- **Game-time spawning**: ScriptRunner is a plain Component — never use
  `Future.delayed` for spawns (wall-clock ignores `pauseEngine()` and breaks
  pause/revive).
- **Combo + graze + Overdrive** (`combo_graze.dart`): kill chains drive a
  ×1-×4 score multiplier (breaks on landed hits). Grazes score with the combo,
  extend the chain and fill the Overdrive meter (formation wipes charge it
  too); tapping a full meter = 5s piercing beam, ×2 score, bullet-vaporising
  aura. Kill scoring goes through `game.addKillScore`.
- **Pressure** (`intensity_director.dart`, `tuning.dart`): aimed-shot share and
  bullet speed rise per level; clean flying raises fire rate/aim (hits ease it);
  idling draws a sniper volley. The basic gun does NOT shoot bullets down (laser
  and Overdrive do). ALL feel numbers live in `lib/game/tuning.dart`.
  **Early levels are easy on purpose** (owner, Dec 2026: "that's why new users
  leave"): `GameTuning.levelEase` is full on levels 1-3 and fades out by level 8,
  for every player; first runs also get `onboardingEase`, the stronger wins. It
  softens fire, bullet and enemy speed, damage, rocks and bosses, stops the idle
  sniper and repairs the hull between levels. Never for Daily Run, Sector Cup or
  Knife Edge. `test/beginner_run_test.dart` flies levels 1-3 without dodging and
  fails if they get hard again. Levels 1-2 have the small Scout boss.
- **Room to dodge**: the ship in flight (`flight_ship.png`) is smaller than the
  menu one and only the middle of its hull can be hit. Don't enlarge either.
- **Good or bad at a glance** (owner, Dec 2026: "it looks like noise"): a solid
  badge with a light symbol, its name and closing brackets = take it; open
  outlines, spikes and pointed stars with a clear edge = danger; scenery only
  ever uses the faint "mist" tone. Nothing hostile may look like a badge. Look:
  `RETRO_PICKUPS=1 RETRO_PREVIEW=<folder> flutter test test/retro_preview_test.dart`.
- **Four ways to fly** (`models/control_settings.dart`): Drag (default), D-pad,
  Joystick (the old analog "D-Pad"), Keypad (2/4/6/8, corners diagonal, 5 =
  FIRE, or missile while auto-fire is on). `ControlSettingsService` keeps them
  per device in SharedPreferences and a running game follows it live; the old
  synced `dPadEnabled` / position are only a fallback and are still written.
  `FlightPad` / `FireButton` use raw pointers and always let go;
  `game.releaseInputs()` runs on pause. `FlightControlsScreen` opens from
  Settings, Pause, a small button in the very first run, and once after it.
  Pictures: `CONTROLS_PREVIEW=<folder> flutter test test/flight_controls_test.dart`.
- **Upgrade draft** (`run_upgrades.dart`, `widgets/gameplay/upgrade_draft_overlay.dart`):
  pick 1 of 3 after every level clear; stacks for the run only.
- **Hangar** (`hangar.dart`, `services/hangar_service.dart`, `screens/hangar_screen.dart`):
  permanent coin upgrades stored as UnlockedItems type `hangar`
  (`hangar_<stat>_<level>`, synced via the unlocked-item outbox) + ship frames
  unlocked by campaign clears; applied at run start via `HangarLoadout`.
- **Daily Run** (`services/daily_run_service.dart`): date-seeded `game.rng`
  (shake uses its own RNG) attributed to today's backend "Daily Challenge"
  tournament. Tournament runs play under the tournament's mode.
- **Bosses** (`components/bosses/`): per-type multi-phase kits (BossBrain/
  BossPhase/BossAttack) — EVERY attack telegraphs and aim is captured at
  windup start; phase flips clear boss bullets + flash + hit-stop.
  The hull has momentum (`Boss._glide`): never set its position in a way that
  jumps. `test/boss_motion_test.dart` flies whole fights and fails on a jump;
  autopilot builds log `[BOSS] ... worst N` / `JUMP` to logcat.
- **Boss lasers and rams** (`bosses/boss_laser.dart`, `DashSweepAttack`): every
  beam comes out of a `LaserEmitter` (the mouth, or a small gun the boss sends to
  that row on a thick arm), never from empty space, and hurts only while it is
  wide. Twin lasers and the grid use fixed rows, so the boss first lines up with
  their middle (`_lineUpForLasers`) and the cannons come out of it evenly.
  `RowBandMarker` rails close in and arrows run the way the attack comes. The
  attack's name pops over the boss.
- **A boss attack must make sense** (owner, Dec 2026: "some just look weird"):
  it comes out of something you can see, flies at the player, and its warning
  has the shape of the attack. Fan = every lane shown (`LaneFanMarker`); wall = a
  gate at the ship's end (`SafeGapMarker`); door volley = `DoorMarker`; rings and
  spiral = `VolleyMarker`, front half only; mortar = shells that burst in the air
  inside their `BlastMarker`; shard rain = `ShardBomber`, shoot it down to stop it;
  rake = `RakeGun` turning with its shots. Only one "go here" sign at a time
  (`Boss._signUp`). New markers must be added to `Boss._clearAttackFx`.
  `test/boss_attacks_test.dart`.
- **Nothing pops in or out** (owner, Dec 2026): a lost ship explodes, stays gone
  `shipDownSeconds`, then the next one flies in (`PlayerShip.goDown/flyIn`);
  hits show on the ship (flash, jolt, ring, hull bar), at the screen edge and in
  the HUD, none of it tied to the shake setting. Cleared bullets fade
  (`EnemyBullet.vanish`), HUD banners leave through `_FadeAway`. New things need
  an entrance and an exit too. `test/hit_feedback_test.dart`; pictures:
  `ATTACK_PREVIEW=<folder> flutter test test/attack_preview_test.dart`.
- **Every level has its own sky** (`levels/backdrop_def.dart` data,
  `components/backdrop_painter.dart` art, `components/backdrop.dart` motion):
  nebula, one landmark, two far skylines, a rare shooting star / battle flash,
  darker during the boss. A new level needs its own sky.
  Keep it dim: `test/backdrop_test.dart` caps the brightness so bullets stay
  readable, and `BACKDROP_PREVIEW=<folder>` makes it save every sky as a PNG.
  It must read as SPACE (owner, Dec 2026): black sky, visible stars, colour only
  in one nebula band, a low bare horizon; no full-screen colour wash, nothing
  that looks like trees, a city or clouds. Check all levels with
  `LEVEL_PREVIEW=<folder> flutter test test/level_preview_test.dart`.
- **Mission briefing** (`widgets/mission_briefing.dart`, shown by
  `pre_game_loading_screen.dart`): boss, hostiles and record come from the
  level's own script (`MissionIntel`). About 2.4 s, a tap skips it; the first run
  never sees it.
- **Replays** (`replay_recorder.dart`, `models/game_replay.dart`): positions ten
  times a second, last 60 s of a finished run, packed as 16-bit numbers and
  redrawn by `replay_viewer_screen.dart`. It only watches the game. A new kind of
  thing in flight needs a case in `ReplayRecorder._look`. Pictures:
  `REPLAY_PREVIEW=<folder> flutter test test/replay_test.dart`.
- **Terrain is gameplay**: `TerrainStrip` bands animate (SetPieceEvent
  corridor squeezes; growth rate-clamped; a rising band displaces the
  player without damage). `EnemyType.turret` mounts floor/ceiling.
- **Pooling** (`pools.dart`): bullets/sparks/flashes/popups are
  always-mounted activate/deactivate pools — never construct
  PlayerBullet/EnemyBullet directly; use `game.pools.*`.
- **Sprites**: all components render from `game_assets.dart` paths preloaded
  into `Flame.images` by the pre-game loader (memoized; re-awaited in onLoad).
- **Progress**: per-level bests live in Drift (`StageProgressDao`,
  monotonic merge, stars via `CampaignCatalog.starsFor`); each level clear
  persists incrementally from `gameplay_screen.dart`; sync goes through the
  outbox to `/sync/stage-progress` (absorbing merge server-side).
- Start level rides **route extras** (`levelSelect → playLoading → game`),
  never a cubit. One revive per run (ad / 200 coins); armed store power-ups
  inject via `run_effects.dart`.

## Structure
- `lib/game/` — Flame gameplay (logic off-limits; reskin via palette/render only).
- `lib/theme/` + `lib/ui/cs/` — the LCD design system (barrel `lib/ui/cs.dart`).
- `lib/screens/` — full screens. `lib/widgets/` — shared widgets/overlays.
- `lib/data/` — Drift `database/`, `daos/`, datasources (local cache / remote api).
- `lib/services/` — app services incl. `sync/sync_engine.dart`, `data_sync_service.dart`,
  `unified_user_service.dart`, audio/haptics/ads/analytics, etc.
- `lib/presentation/bloc/` + `lib/providers/` — state. `lib/core/` — DI + network.
- `lib/router/` — go_router. `lib/models/` — DTOs/models. `lib/utils/` — constants/helpers.

## ⚠️ Releasing a new version (macOS / App Store Connect sessions read this)
When you submit a new version on **App Store Connect**, set (or confirm) the
version's App Information URLs to the Cosmo Strike backend pages:
- **Marketing URL:** `https://cosmostrike.pranta.dev/marketing`
- **Support URL:** `https://cosmostrike.pranta.dev/support`
- **Privacy Policy URL:** `https://legal.pranta.dev/privacy/html?projectName=cosmo_strike`

On **Google Play**, the listing's developer website is
`https://cosmostrike.pranta.dev` (it serves the marketing page and AdMob's
`/app-ads.txt`).

**AdMob (both apps):** AdMob looks for `app-ads.txt` on the domain of the
store listing's website — the App Store **Marketing URL** for the iOS app,
the Play **developer website** for the Android app. So after the URLs above
are set (or changed), open AdMob → Apps → each Cosmo Strike app →
**app-ads.txt** and make sure it points at / finds
`https://cosmostrike.pranta.dev/app-ads.txt` (use "Check for updates";
the crawl can take up to 24h). If the backend domain ever changes, update
the store URLs and re-verify in AdMob, or ad demand drops.

The pages live in the backend repo
(`../cosmo-strike-dotnet-api/src/CosmoStrike.Api/wwwroot/`, see its
CLAUDE.md "Public pages"). If a release changes features, prices, Settings
labels or screenshots, update those pages too: they only make claims the
app really backs. The backend must be redeployed on the VPS for page
changes to go live.

### macOS: START HERE for the next iOS release (updated 2026-12-25)
Android is live on 3.7.3 (32). The App Store version is still 3.7.0, so iOS
players are missing 3.7.1-3.7.3: the ship-and-sun icon, animated splash, faster
startup, levels 13-24 with a sky per level, rebuilt boss lasers and rams, hit
feedback and the fly-in after losing a ship. All of it is shared Dart code
except the splash, but **none of it has been run on an iPhone or iPad yet**.

1. **Pull both repos** (this one and `cosmo-strike-dotnet-api`). These files are
   git-ignored, so copy them from another machine if missing: `.env`,
   `lib/firebase_options.dart`, `ios/Runner/GoogleService-Info.plist`
   (see `IOS_FIREBASE_SETUP.md`).
2. **Dependencies:** iOS uses Swift Package Manager; there is no Podfile, so no
   `pod install`. Run `flutter pub get`, and commit `Package.resolved` if the
   build changes it.
3. **Check:** `flutter analyze` ("No issues found!") and `flutter test`.
4. **Launch first**: see "check the launch" below.
5. **Test on an iPhone and an iPad:**
   - Levels 13+ download from `https://cosmostrike.pranta.dev/public/level-packs/`
     once the player is within 7 levels of them (so from level 6). Check they
     appear on the campaign screen, still play in airplane mode afterwards,
     and that levels 1-12 are fine with no network at all.
   - Boss lasers, rams, the hit flash, losing a ship and the next one flying in.
   - Smoothness, with the autopilot build (see "Profiling / demo mode").
     Never ship that build.
   - Mark each device as a test device (version chip x7) so it stays out of
     the player numbers.
6. **Version:** `pubspec.yaml` is shared with Android. Reuse 3.7.3+32 if that
   build number is unused on App Store Connect, otherwise bump the build.
7. **Build:** `flutter build ipa --release
   --export-options-plist=ios/ExportOptions.plist` (manual signing: needs the
   "Apple Distribution" certificate and the "Cosmo Strike" profile). The owner
   uploads, or OKs the upload.
8. **App Store Connect:** URLs as above, then the listing + screenshots section
   below. What's New = the 3.7.3 changes listed above. Ask the owner before
   submitting for review.
9. **When iOS is live:**
   - In the API repo's `wwwroot/marketing.html`, delete the "On iPhone the
     campaign currently has the first 12 levels" line and change "20+ levels on
     Android" to "20+ levels". The owner redeploys the API.
   - Change the "4 sectors · 12 levels" slide in
     `tools/marketing/render_marketing.py` to "20+ levels" and re-render
     (do this before uploading the new screenshots).
   - Update this section.

**Owner's rules that aren't in the code:** never create git tags; commit or push
only when asked; never link AdMob to Google Ads; ask before sending anything for
review; in store text say "over 20 levels", never the exact count; no level
packs past 24 unless real players pass level 20 (see "Are players running out of
levels?").

### macOS: iOS notes from 3.4.0-3.7.0 (Nov 2026)
Check App Store Connect for what is already done before repeating a step.
- **Ad adapters:** 3.4.0 added `gma_mediation_unity` + `gma_mediation_liftoffmonetize`
  (Unity Ads / Liftoff bidding, already mapped in AdMob's iOS mediation
  groups). Swift Package Manager pulls them in.
  The 171 SKAdNetwork IDs they need are already in `ios/Runner/Info.plist`.
- **60 FPS cap:** `CADisableMinimumFrameDurationOnPhone` is now `false` on
  purpose, so iPhones run at 60 Hz (the game is tuned and profiled at 60 only;
  Android does the same via `preferredRefreshRate` in `MainActivity`). Don't
  flip it back. ProMotion iPads can still run 120 Hz.
- **Paywall perks:** the shared `StrikeCommandOffer` no longer lists "Lucky
  draw: rarer pickups" or "More in-flight pickups": the game never
  implemented them. The ONLY real Strike Command perks are: no ads; every
  Livery, Exhaust and Sector; 1.5× credits; the Frontline Command lane
  (plus the Tactical Gear / Cup Pass resupply the offer lists). Nobody is
  subscribed to anything (owner, Nov 2026).
- **App Store Connect cleanup to mirror what was done on Google Play
  (2026-11-19). Use Claude in Chrome on appstoreconnect.apple.com → Cosmo
  Strike → Monetization:**
  - *Subscriptions → Strike Command group* (`command_monthly`,
    `command_annual`): check each localization's Display Name and
    Description and the group's display name. Remove any claim beyond the
    real perks above (no "Lucky draw", no "pickups", no Snake-era words:
    skins/trails/themes/coins/Battle Pass/tournament). Play's versions list
    no benefits at all.
  - *Old Pro subscriptions* (`pro_monthly` / `pro_yearly`, pre-3.2
    "Cosmo Strike Pro"): on Play their base plans are inactive, so they
    can't be bought; their benefits were cut to just "No ads" and they were
    renamed "Retired - Cosmo Strike Pro Monthly/Yearly". On App Store
    Connect, remove them from sale (or leave them unavailable) and replace
    any Snake-era description the same way. The app only uses these IDs to
    label old purchase-history rows (`settings_screen._getTypeFromProductId`),
    so retiring them is safe.
  - *In-App Purchases:* Play has 33 one-time products, all already on the
    3.2 names (Cup Passes, Fleet Kits, Sectors, Exhausts, Liveries, Credits;
    see `docs/rebrand/REBRAND_SPEC.md`). Confirm the iOS display names and
    descriptions match and none still say skins/trails/themes/coins.
  - *App Store description / promotional text:* the Play listing describes
    Strike Command as "no ads, every Livery, Exhaust and Sector, 1.5×
    credits and the Frontline Command lane" — use the same claims.
  - Don't change prices, product IDs or availability of the live
    `command_*` products.
- **Liftoff iOS app** is still "not live yet" in Liftoff (store link pending).
- **Release-test on an iPhone:** both Strike Command entry points (Home →
  Command, Armory → Command) show the same plans, trial and price line; the
  Supply Drop shows once per launch and stays closed; the HUD/pause/quit
  confirm look right.

### macOS: check the launch (new, Dec 2026)
`LaunchScreen.storyboard` is now only the ship in the middle, and
`SceneDelegate.swift` is empty again: the splash itself is Flutter
(`lib/widgets/launch_splash.dart`). Edited on Windows, never built. Check on an
iPhone and an iPad that the ship doesn't jump when Flutter takes over from the
storyboard, that it clears onto Home, and that Reduce Motion skips the movement.

### macOS: App Store listing + screenshots refresh (to do, from Nov 2026)
Google Play got a refreshed listing on 2026-11-23 (in review then). The App
Store still shows the Nov 13 iOS shots: old 10-item text nav on Home, old HUD,
no Directives / level-clear shots. Mirror Play on the Mac:
1. **Build + install 3.7.3 (32)+** on the iOS simulators (iPhone 6.9" and
   iPad 13"). Use an account with progress (Best/credits/levels) for the menu
   screens, not a fresh guest.
2. **Capture raws** into `iphone_screenshots/` and `ipad_screenshots/` using the
   SLIDES names in `tools/marketing/render_marketing.py` (01_home,
   02_gameplay_formation, 03_gameplay_graze, 04_gameplay_boss, 05_level_clear,
   06_directives, 07_hangar, 08_armory_liveries, 09_campaign, 10_sector_cups,
   11_frontline). For busy action shots build the autopilot:
   `flutter build ios --release --dart-define=COSMO_AUTOPILOT=true
   --dart-define=COSMO_AUTOPILOT_LEVEL=4 --dart-define=COSMO_AUTOPILOT_CLEAR_HOLD=8`
   and grab frames (`xcrun simctl io booted screenshot`) during formations /
   grazes / bosses / a settled level clear. Never ship the autopilot build.
3. **Render:** `python3 tools/marketing/render_marketing.py app-store`
   → `app-store-screenshots/` (iPhone, 10) and `app-store-ipad-screenshots/`
   (iPad, 10). The Android raws/outputs are already done; leave them.
4. **App Store Connect (Claude in Chrome):** upload both sets (replace all),
   then mirror `docs/store/PLAY_LISTING.md`: name/subtitle ("Cosmo Strike" +
   subtitle "Arcade Space Shooter", 30 chars), promotional text, description
   and keywords (space shooter, shoot em up, arcade, shmup, offline, boss,
   bullet, galaxy, spaceship — no competitor names). Keep Marketing/Support/
   Privacy URLs as in "Releasing a new version" above.
5. **App icon + translations (Dec 2026):** the iOS icon set was regenerated
   with the ship-and-sun icon (ships with the next iOS build). Play's listing is
   now in 8 more languages (`docs/store/play_listing_translations.json`);
   add the same localizations on App Store Connect (name/subtitle/
   description/keywords).
6. **iOS-only items:** the house-ad creative for iOS is in
   `marketing/house-ads/` (App Store link); the "More games" card spec is
   `marketing/cross-promo/MORE_GAMES_SPEC.md`.
7. Commit raws + renders. Never git tags.

## Workflow
- **While working on the look:** `flutter run -d <device>` with hot reload /
  restart, not release builds (owner, Dec 2026). Debug is signed with the release
  key so it installs over the store build without losing progress. Only one
  Gradle build at a time: other sessions share this PC and its memory.
- **Profiling / demo mode:** `flutter build apk --release
  --dart-define=COSMO_AUTOPILOT=true [--dart-define=COSMO_AUTOPILOT_LEVEL=N]`
  boots straight into an invincible autopilot run that loops through the
  levels and never saves progress. `lib/debug/perf_monitor.dart` logs
  `[PERF]` (fps, build/raster percentiles, frames over the 16.7 ms budget)
  and `[PERF-SLOW]` (which scene each slow frame belonged to) to logcat
  every 5 s: `adb logcat -s flutter:I | grep PERF`. Release-signed so it
  installs over the store build. Never ship with the define.
- Run `flutter analyze <file>` after edits and fix until **"No issues found!"**
  before committing.
- **Launch splash:** `lib/widgets/launch_splash.dart` (owner, Dec 2026: ship on
  the left, content on the right). main.dart runs it before anything else, then
  the real app draws it over every screen until Home is ready: name, a real
  loading bar (`LaunchSplash.report`), a tip, signal and battery filling up.
  Then the ship dashes off and the LCD breaks up onto Home. The phone's own
  launch picture (Android `splash_launch.xml` / `launch_background.xml`, iOS
  storyboard) can only be centred, so it is just the ship; Flutter starts from
  the same picture and `LaunchOverlay.kt` hides the hand-over. Hull and dot size
  live in `tools/retro/build_brand.py`, `LaunchOverlay.kt` and
  `launch_splash.dart`: change them together. `flutter_native_splash` is gone;
  don't add it back. Look: `SPLASH_PREVIEW=<folder> flutter test
  test/launch_splash_test.dart`. `AdService` starts after it has cleared.
- **Edge-to-edge (Play Console):** `MainActivity` calls
  `WindowCompat.enableEdgeToEdge(window)` and hides the bars via
  `WindowInsetsControllerCompat`. Never pass bar colours to
  `SystemUiOverlayStyle` in Dart: they route through Android's deprecated
  `setStatusBarColor`/`setNavigationBarColor`, which Play flags.
- **R8:** keep `proguard-rules.pro` minimal — no blanket
  `-keep class <sdk>.** { *; }` (SDKs ship consumer rules; blanket keeps
  disable optimization and Play flags it). After any R8/dependency change,
  release-test sign-in, purchases, ads and notifications.
  Launcher icon config lives in `flutter_launcher_icons.yaml` at the app root
  (it overrides pubspec; never duplicate it there).
  **One brand mark everywhere** (Dec 2026): logo 01 "Twin Engine"
  (`docs/retro/logo/`) for the store icon, launcher, splash and Home. Regenerate
  all of it with `python tools/retro/build_brand.py`, then
  `dart run flutter_launcher_icons`.
  Icon sources in `assets/branding/` (not bundled).
- ⚠️ `.env` ships as a Flutter asset; AGP 9 drops dot-files from release
  APK/AABs unless `androidResources.ignoreAssetsPattern` (app
  `build.gradle.kts`) omits the dot-file rule. Keep it, and after toolchain
  bumps confirm `assets/flutter_assets/.env` is in the release APK.
- Drift schema is currently collapsed to **schemaVersion 1**; changing tables may
  require an `adb shell pm clear com.pranta.cosmostrike` on dev devices.
- Keep home-screen walkthrough `GlobalKey`s (`HomeWalkthrough.*`) attached to their
  logical widgets after any re-layout.

## Ad mediation (shared AdMob account)
This app is part of the owner's shared AdMob account with mediation (Unity Ads, Liftoff,
and Open Bidding exchanges). Read `docs/AD_MEDIATION.md` before any ads work: it lists
this app's AdMob IDs, which ad units sit in the shared mediation groups, the app-ads.txt
rule, and how to add the Unity/Liftoff adapters.
