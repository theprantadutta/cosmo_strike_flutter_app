# Taking the store screenshots

Same steps for Android (Windows) and iOS (Mac). One capture folder per device
type, same file names everywhere, one script turns them into store images.

| Platform | Raw captures | Store images |
|---|---|---|
| Android phone | `android_phone_screenshots/` | `play-store-screenshots/phone` |
| Android tablet | `android_tablet_screenshots/` | `play-store-screenshots/tablet-7in`, `tablet-10in` |
| iPhone 6.9" | `iphone_screenshots/` | `app-store-screenshots/` (2868x1320) |
| iPad 13" | `ipad_screenshots/` | `app-store-ipad-screenshots/` (2752x2064) |

## 1. Prepare the account
Both accounts are throwaway test accounts (owner, Dec 2026): grant and seed
them freely, never ask about their progress.
- Windows / Android devices: `realjohndoe276@gmail.com`
- macOS / iOS: `theprantadutta@gmail.com`

In the API repo (`../cosmo-strike-dotnet-api`, needs its `.env`):

    dotnet run grant-pro-to-user.cs -- grant <email>
    dotnet run seed-screenshot-data.cs -- seed <email>

The account must have signed in to the app once before. Seeding gives it nine
cleared levels, credits, a Hangar, commendations, Frontline tier 8 and friends,
and puts 12 made-up pilots on the **live** leaderboards. **Real players see
them, so remove them as soon as the captures are done** (step 5).

Seed first, then sign in on the device: the data is only downloaded at the first
sign-in. Already signed in? Sign out in the Pilot File and sign in again.
Check on Home: BEST 121K, FRONTLINE T8, level 10.

## 2. The build
- Menus: a debug build against the live server:
  `flutter run -d <device> --dart-define=COSMO_API_URL=https://cosmostrike.pranta.dev`
  (without the define, a debug build looks for the server on the desk; the iOS
  simulator cannot run release builds at all).
- Action shots: the self-flying build. Add `--dart-define=COSMO_AUTOPILOT=true
  --dart-define=COSMO_AUTOPILOT_LEVEL=5 --dart-define=COSMO_AUTOPILOT_CLEAR_HOLD=8`.
  Level 5 has the best swarm in its first 15 seconds; its boss fires the twin
  lasers near the end of the fight.
  It cannot die and saves nothing. Use the same bundle, so it keeps the
  backlight you chose. **Never ship it**; put the normal build back afterwards.
- Samsung devices dim and lock the screen when nobody touches it: tap an empty
  spot every 20 seconds or so during a long self-flying run.
- On a real device, mark it as a test device first (Settings, About, version
  chip x7).

## 3. The captures
iOS: `xcrun simctl io booted screenshot <file>.png`, simulator in landscape,
iPhone 6.9" and iPad 13". Android: `adb exec-out screencap -p`.
Take many frames during a flight and keep the best one. No system bars, no
rating or permission windows, no half-faded score panel.

Handset and Afterburn are backlights: Armory, Backlights.

| File | Backlight | What it shows |
|---|---|---|
| `01_home` | Handset | Home |
| `02_formation` | Afterburn | self-flying: a wave of enemies and shots |
| `03_boss` | Afterburn | self-flying: twin lasers firing, boss between them |
| `04_close_call` | Handset | self-flying: shots right past the ship, "CLOSE +15" showing |
| `06_controls` | Handset | Settings, Flight controls |
| `07_hangar` | Afterburn | Hangar |
| `08_level_clear` | Handset | Level clear with three stars |
| `09_liveries` | Afterburn | Armory, Liveries, scrolled to the pictures |
| `10_campaign` | Handset | Campaign |
| `11_directives` | Afterburn | Directives after one finished run |
| `12_standings` | Handset | Standings, Global |
| `home_handset` `home_afterburn` `home_graphite` `home_contrast` `home_crimson` `home_abyss` `home_ion` `home_aurora` `home_solar` | each its own | Home, for the "Pick your glow" slide (05) |

Copies of the best ones, plus pause and game over, are the README pictures in
`screenshots/` and `tab_screenshots/` (Android only).

## 3b. All languages at once: the screenshot tour
The game walks itself through every picture in ten languages while a script saves
them. Account and test-device steps as above.

    python tools/marketing/capture_tour.py <serial> <folder>     # start first (Android)
    flutter run -d <serial> --dart-define=COSMO_API_URL=https://cosmostrike.pranta.dev --dart-define=COSMO_SHOT_TOUR=menus
    ... --dart-define=COSMO_SHOT_TOUR=flight --dart-define=COSMO_AUTOPILOT=true --dart-define=COSMO_AUTOPILOT_LEVEL=5 --dart-define=COSMO_AUTOPILOT_CLEAR_HOLD=8

`COSMO_SHOT_LANGUAGES=de,hi` limits it. The flight tour stops the same moment and
shows it in every language, so pick one good moment and use it for all of them.
`check_*` pictures are only for looking at: is any text cut off? Run it as a debug
build, so the log also names every overflow. Copy the chosen ones to
`<raw folder>/<Play code>/` (`de-DE`, `hi-IN`, `es-419`, ...) under the names above.
`COSMO_SHOT_SCREENS=09_liveries,11_directives` retakes only those menu pictures.
Translated captures stay on the PC (git-ignored); only English ones and the finished
store images are committed. The A24 draws its side-panel handle into every capture:
`tools/marketing/remove_edge_handle.py` works it out and removes it. The test account
needs premium until the last capture, or ads show up on the tablet.
Headlines per language: `tools/marketing/slides_l10n.json`. **Never ship a tour build.**

**iOS simulators:** the same tour, with `flutter run` piped into the script
(`capture_tour.py ios:<udid> <folder>`). Exact commands: `docs/MACOS_HANDOFF.md`,
section 4. Tested with a fake simulator only, so try one language first.

## 4. Store images
Needs Python with Pillow, and Google Chrome.

    python3 tools/marketing/render_marketing.py app-store     # Mac
    python tools/marketing/render_marketing.py play-store     # Windows
    python3 tools/marketing/render_banners.py                 # feature graphic, App Store header

Headlines and order are the `SLIDES` table in the script: Play gets the first 8,
the App Store the first 10. A missing capture is skipped and named. Look at
every image before calling it done. In text say "over 20 levels", never the
exact number.

## 5. Clean up, always

    dotnet run seed-screenshot-data.cs -- delete <email>

That removes the made-up pilots, their scores and the seeded runs from the live
boards. Then put the normal build back on the device. Ask the owner before
uploading anything to a store.
