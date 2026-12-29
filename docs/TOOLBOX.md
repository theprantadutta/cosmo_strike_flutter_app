# Toolbox: autopilot, screenshot tour, seeding, keywords

For any future session, Mac or Windows. All of it is on `master`; there is no separate
autopilot branch any more.

| I want to | Go to |
|---|---|
| See the game play itself, measure frames | Autopilot, below |
| Store pictures in ten languages | Screenshot tour, below; full steps in `store/SCREENSHOTS.md` |
| A test account that looks well played | Seeding, below |
| Words for a store listing | `store/KEYWORDS.md` (Play and App Store steps) |
| The current iOS job list | `MACOS_HANDOFF.md` |
| Real player numbers | `dotnet run retention-query.cs` in the API repo |

## Autopilot

Switched on only while building, with `--dart-define`. A normal build has none of it.

| Define | What it does |
|---|---|
| `COSMO_AUTOPILOT=true` | Opens straight into a run that flies itself and never ends |
| `COSMO_AUTOPILOT_LEVEL=5` | Start level, default 1. 13 and up need their level pack downloaded |
| `COSMO_AUTOPILOT_CLEAR_HOLD=8` | Seconds to stay on "level clear", default 2 |
| `COSMO_PERF_LOG=true` | Frame log only, you fly yourself |

    # simulator (debug only, it can't run profile or release)
    flutter run -d <udid> --dart-define=COSMO_API_URL=https://cosmostrike.pranta.dev \
      --dart-define=COSMO_AUTOPILOT=true --dart-define=COSMO_AUTOPILOT_LEVEL=5

    # real iPhone or iPad, for frame numbers
    flutter run --profile -d <udid> --dart-define=COSMO_AUTOPILOT=true

- The ship cannot be destroyed, picks its own upgrades and saves nothing: no progress, no
  scores, no analytics, no telemetry, no rating window.
- Every 5 s it logs `[PERF]` (frames per second, slow frames) and `[PERF-SLOW]` (the scene a
  slow frame was in). On iOS they are in the `flutter run` output, on Android in
  `adb logcat -s flutter:I`. Numbers from a simulator or a debug build mean nothing.
- How it works: `lib/debug/demo_mode.dart` reads the defines, Home opens the run,
  `lib/game/autopilot.dart` decides ten times a second (dodge, line up, collect, use
  missiles and Overdrive), `lib/debug/perf_monitor.dart` logs.
- A new screen or window that opens by itself must check `DemoMode.enabled`, or it stops the
  autopilot.
- **Never ship a build with these defines.** Afterwards put a normal build back on the device.

## Screenshot tour

`lib/debug/shot_tour.dart` shows each screen in each language and prints
`[SHOT] language/name`; `tools/marketing/capture_tour.py` saves a picture for each line.

| Define | What it does |
|---|---|
| `COSMO_SHOT_TOUR=menus` | Home in nine backlights, then every menu screen |
| `COSMO_SHOT_TOUR=flight` | With the autopilot: stops one moment, shows it in every language |
| `COSMO_SHOT_LANGUAGES=de,hi` | Only these |
| `COSMO_SHOT_SCREENS=09_liveries` | Only these menu pictures |

- Mac commands: `MACOS_HANDOFF.md`, section 4. Android: `store/SCREENSHOTS.md`, 3b.
- **Add a screen:** one line in `_screens` (name, backlight, route). For a store picture also
  add it to `SLIDES` in `tools/marketing/render_marketing.py` and its headline to
  `slides_l10n.json`.
- **Add a language:** put it in `Tr.languages` (`lib/l10n/tr.dart`), add
  `assets/l10n/<code>.json` (rules: `L10N.md`, `tools/l10n/TRANSLATING.md`), and its store
  code and headlines in `slides_l10n.json`. The tour then includes it by itself.
- It also finds layout mistakes: the debug log names every overflow, in every language.

## Seeding the test account

Run in the API repo. These scripts write to the **live** database.

| | Account (throwaway, seed freely) |
|---|---|
| Mac / iOS | `theprantadutta@gmail.com` |
| Windows / Android | `realjohndoe276@gmail.com` |

The scripts use the Windows account when you give no email, so on the Mac always give one.

    dotnet run grant-pro-to-user.cs -- grant <email>
    dotnet run seed-screenshot-data.cs -- seed <email>
    # ... sign in on the device, take the pictures ...
    dotnet run seed-screenshot-data.cs -- delete <email>
    dotnet run grant-pro-to-user.cs -- revoke <email>

1. The account must have signed in to the app once before.
2. Seed first, then sign in: a device downloads the data only at its first sign-in. Already
   signed in? Sign out in the Pilot File and sign in again.
3. Right when Home shows BEST 121K, FRONTLINE T8, level 10.
4. **Always run `delete` after the last picture.** Real players see the made-up pilots on the
   leaderboards. It removes those and the three seeded runs; the account keeps its progress.
5. Keep premium until the last picture, or ads get into the shots.
