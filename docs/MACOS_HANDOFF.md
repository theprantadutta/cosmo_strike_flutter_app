# Mac handoff: Space Shooter Classic 4.1.0 on iOS

Written on Windows, 2026-12-29, updated 2026-12-31: **release 4.1.0 on iOS and skip
4.0.0 and 4.0.1.** Work from top to bottom. The game was **Cosmo
Strike** until 4.0.0. Read `CLAUDE.md` first; the parts used here are linked. How the
autopilot, screenshot tour, seeding and keyword search work: `docs/TOOLBOX.md`.

**Your jobs**
1. Get 4.1.0 running on the iPhone and iPad simulators and check it (sections 2-3).
2. Take new iPhone and iPad screenshots **on the simulators**, in every language (4).
3. Update the marketing and support pages with those iOS pictures (5).
4. **Lower the App Store prices** and set the three country groups (6, step 5).
5. Update App Store Connect by hand in Chrome and submit, with the owner's OK (6).

## 1. What changed and where things stand

| | State on 2026-12-31 |
|---|---|
| Google Play | 4.0.0 (33) and the new listing in 10 languages are **live** since 2026-12-29. 4.0.1 (34) was sent for review on 2026-12-30. 4.1.0 (35) is prepared on branch `play-feedback`; look at `master` and Play Console for its state |
| Play products | All 33 products and both subscriptions have their new names and descriptions, live. **New lower prices with three country groups since 2026-12-31** (`docs/PRICES.md`) |
| App Store | **Cosmo Strike 3.7.3**, live since 2026-12-26, old look. Nothing of 4.x was ever built or run on iOS. Old prices |
| Legal pages | Text updated in the `privacy-project` repo (section 7) |
| Marketing + support pages | **Still say Cosmo Strike. Yours to do** |

New in the app since 3.7.3, all shared Dart code unless noted:
- Retro phone-LCD look on every screen; nine Backlights recolour the whole app.
- New name, "Twin Engine" logo and icon, new launch splash (iOS storyboard and
  `SceneDelegate.swift` changed, **never built**).
- Ten languages (`docs/L10N.md`), picker in Settings, Arabic included.
- Four ways to fly: drag, D-pad, joystick, phone keypad.
- Easier levels 1-3, fairer bosses, clearer pickups, mission briefing, replays.
- Levels 13+ download from the API. Nothing before the first run (no tour).
- Subscription renamed **All Access** (was Strike Command); Sectors are now
  **Backlights**; liveries and exhausts have new names (`docs/retro/PRODUCTS.md`).

New in 4.0.1, nothing players notice except the privacy screen:
- Analytics: `level_start`, `level_end`, `ship_lost`, credits earned and spent, player
  properties, and `screen_view` for every screen (before, only the loading screen). All
  new names are already registered in GA4: `docs/analytics/GA4_CUSTOM_DEFINITIONS.md`.
- Play time is saved when the app is left mid-run, and counted once.
- Privacy policy 2.2 is inside: players who accepted an older one accept once more.

New in 4.1.0 (from the owner's play test), all shared Dart code:
- Boss fights: six new attacks, dealt like cards so they don't repeat; the next one waits
  until the last one's shots have passed; the boss lines up first and never slides or
  shakes during an attack; 1.2 s of safety after a hit; no snipers while a boss lives.
- Badges with words for a hit, a lost shield and a lost ship.
- Small phones see as much space as large ones (at least 860 x 390 units). iPads see more.
- New Arm gear screen; no scrollbars, lists show a small "more" arrow instead.
- Directives are always there, also offline and as a guest.
- More rewarded ads, each with a daily limit: credits, free gear, a second upgrade, extra
  credits after a level, swapping a directive.
- Banners: **iPad and Android tablets only**, in a space that is kept free from the start,
  so nothing moves when the ad arrives.
- Supply Drop days 3, 5 and 7 now really hand over the gear they show.
- Every popup has a close key. Privacy policy screen is 1:3.

**Never change:** bundle ID `com.pranta.cosmostrike`, product IDs, saved IDs,
API contracts, the domain `cosmostrike.pranta.dev`, class names.

### Owner's rules
- App Store Connect and Play Console: **by hand in Claude in Chrome**. No scripts, no
  API, no extra setups nobody asked for. Close your Chrome tabs at the end.
- Ask before: uploading a build, submitting for review, pushing, deploying.
  Never create git tags. Never type passwords; the owner does.
- Commit messages: no co-author lines, no AI or company names.
- Store text: only true claims, "over 20 levels" (never the exact number), no other
  game's or phone maker's name, nothing from Snake Classic (3.1.1 was rejected as
  spam under guideline 4.3(a) for looking like it).
- "Stop" means stop everything at once.

## 2. Set up

1. Everything is on **`master`** in both repos (merged 2026-12-29, together with the
   Mac's 3.7.3 assets and the Apple subscription fix in the API). Pull both.
2. Git-ignored files, copy them over if missing: `.env`, `lib/firebase_options.dart`,
   `ios/Runner/GoogleService-Info.plist`; in the API repo `.env` (for the seed scripts).
3. Generated Dart files are git-ignored too:

       flutter pub get
       dart run build_runner build --delete-conflicting-outputs
       flutter analyze          # must say "No issues found!"
       flutter test

4. iOS uses Swift Package Manager: no Podfile, no `pod install`
   (`IOS_FIREBASE_SETUP.md` still mentions pods; ignore that). Commit both
   `Package.resolved` files if the build changes them.
5. Only one heavy build at a time. The simulator cannot run release builds.

## 3. Check it on iOS before anything else

    xcrun simctl list devices available
    xcrun simctl boot <udid> && open -a Simulator
    flutter run -d <udid> --dart-define=COSMO_API_URL=https://cosmostrike.pranta.dev

Use an **iPhone 6.9"** (Pro Max) and an **iPad Pro 13"**. Without the define, a debug
build looks for a server on the desk.

- **Launch:** the ship must not jump when Flutter takes over from the storyboard;
  splash clears onto Home; Reduce Motion skips the movement.
- **Notch / Dynamic Island and home indicator** in both landscape directions: nothing
  hidden on Home, HUD, pause and the keypad controls.
- **LCD shader** (`shaders/lcd.frag`): picture is sharp, right way up, all nine
  Backlights. It was only ever run on Android.
- Every control type, one boss, game over, replay, level clear.
- Arabic (right-to-left texts), Hindi, Russian, German: no cut-off text.
- Purchases work without signing in (guideline 5.1.1(v), rejected for it once).
  Terms of Use and Privacy links show under every subscription offer.
- **Analytics:** a debug build prints every event as `[Analytics] ...` in the `flutter run`
  output and sends none to Firebase. Clear a level, lose a ship, open a few screens, then
  leave a run with the Home gesture and come back. Each must show once: `level_start`,
  `level_end`, `ship_lost`, `screen_view` per screen, `run_backgrounded`. Checked on an
  Android phone on 2026-12-30, except `screen_view`, which was fixed after that and is
  only covered by `test/screen_view_test.dart`. Never checked on iOS, where leaving the
  app reports its states in its own order.
- **4.1.0:** one whole boss fight on an iPhone and an iPad: every attack can be dodged, the
  boss doesn't jump, the badges read well. Arm gear, Settings and Directives fit on the
  smallest iPhone. On an iPad open Squadron and Commendations: the left column must not
  move when the banner arrives. An ad for credits, free gear and a second upgrade each
  give their reward once.
- Levels 13+ appear once within 7 levels and still play in airplane mode.
- On a real iPhone and iPad: 60 fps, sign-in with Google and Apple, sandbox purchase,
  ads, notifications, App Tracking prompt. Mark each as a test device first
  (Settings → About & Credits → version chip x7).

**Known iOS leftovers to fix**
- `ios/Runner/Info.plist`: the App Tracking text says "Strike Command pilots never see
  ads". Change it to "All Access pilots never see ads".
- `Info.plist` has no `CFBundleLocalizations`, so the App Store would list English only.
  Add `en de es pt id tr vi ru hi ar`, then check that "follow the device" still picks
  the right language.

## 4. Screenshots on the iPhone and iPad simulators

You take these yourself on the Mac. Nothing was captured for iOS on Windows. The owner
wants **the real game in each language**, never a translated headline over an English
screen. Shot list and picture names: `docs/store/SCREENSHOTS.md`.

### 4a. Account
Throwaway test account for the Mac: `theprantadutta@gmail.com`. Seed it freely, don't
ask about its progress. It must have signed in to the app once. In the API repo:

    dotnet run grant-pro-to-user.cs -- grant theprantadutta@gmail.com
    dotnet run seed-screenshot-data.cs -- seed theprantadutta@gmail.com

**Seed first, then sign in** in the simulator: data is only downloaded at the first
sign-in. If already signed in, sign out in the Pilot File and sign in again. Home must
show BEST 121K, FRONTLINE T8, level 10. The seed puts made-up pilots on the **live**
leaderboards, so finish the captures in one go and clean up right after (4e).

### 4b. Prepare the simulator
Rotate to landscape (Cmd+Right arrow). Do the iPhone completely, then the iPad.

### 4c. The tour: menus
The game walks through every screen in ten languages and the script saves each one:

    flutter run -d <udid> --dart-define=COSMO_API_URL=https://cosmostrike.pranta.dev \
      --dart-define=COSMO_SHOT_TOUR=menus \
      | python3 -u tools/marketing/capture_tour.py ios:<udid> ~/ssc-shots/iphone

- The `ios:` part of the script was written on Windows and tested with a fake simulator
  only. Try one language first: add `--dart-define=COSMO_SHOT_LANGUAGES=de`.
- Each line prints the size. Expected: iPhone 2868x1320, iPad 2752x2064. "PORTRAIT"
  means the simulator is not in landscape.
- A picture shows the wrong screen? The app holds each one 2.4 s (`_hold` in
  `lib/debug/shot_tour.dart`); raise it if `simctl` is slower than that.
- `COSMO_SHOT_SCREENS=09_liveries,11_directives` retakes only those.
- The flutter log also prints every overflow. `check_*` pictures are only for looking
  at: is any text cut off? Fix the app, then retake.
- Fallback by hand: `xcrun simctl io <udid> screenshot <file>.png`.

### 4d. The tour: flight, and the store images

    ... same command with --dart-define=COSMO_SHOT_TOUR=flight \
      --dart-define=COSMO_AUTOPILOT=true --dart-define=COSMO_AUTOPILOT_LEVEL=5 \
      --dart-define=COSMO_AUTOPILOT_CLEAR_HOLD=8

It stops the same moment and shows it in every language. Stop with Ctrl+C when you have
a good wave (`02`), twin lasers with the boss between them (`03`), a close call (`04`)
and a level clear (`08`). Use the same moment for all languages.

1. Delete the old files in `iphone_screenshots/`, `ipad_screenshots/`,
   `app-store-screenshots/` and `app-store-ipad-screenshots/`: all show the old game
   and the names changed.
2. English raws go in `iphone_screenshots/` and `ipad_screenshots/`, the others in
   `<folder>/<code>/`, with the codes of `slides_l10n.json` (`de-DE`, `es-419`, ...).
   Translated raws are git-ignored because of their size.
3. `python3 tools/marketing/render_marketing.py app-store` (needs Pillow and Chrome):
   10 images per device and language. "SKIP" names a missing raw.
4. **Look at every image.** Right language, right device, no ads, no permission windows.

### 4e. Clean up, always

    dotnet run seed-screenshot-data.cs -- delete theprantadutta@gmail.com

Then remove premium (`grant-pro-to-user.cs -- revoke ...`) unless the owner wants it
kept. **Never ship a build with a `COSMO_SHOT_*` or `COSMO_AUTOPILOT` define.**

## 5. Marketing and support pages

Files: `cosmo-strike-dotnet-api/src/CosmoStrike.Api/wwwroot/marketing.html`,
`support.html`, `public/css/prism.css`. Background: that repo's CLAUDE.md, "Public
pages". They go live when the owner redeploys the API.

**Pictures come from the iOS screenshots, as before**, through
`tools/build_site_assets.py`. The script still expects the old game, so change it first:
- `raw` maps old file names. Use the new ones (`01_home`, `02_formation`, `03_boss`,
  `04_close_call`, `06_controls`, `07_hangar`, `08_level_clear`, `09_liveries`,
  `10_campaign`, `11_directives`, `12_standings`). There is no new Cups, Frontline,
  Commendations or Exhausts capture: take them too, or drop those pictures.
- `mark` uses `docs/store/logo-mark-prism.png`, the old logo. Use the Twin Engine art in
  `docs/retro/logo/` or `assets/branding/`. The OG card comes from
  `app-store-creative-assets/`, already new.
- It also rebuilds Syne and IBM Plex Mono; use the fonts the app has now.
- Delete the old `screen-*.webp` and `store-*.webp` and check no page still uses them.

**Look:** the pages are in the old dark "prism" style. Restyle them as the lit phone LCD
(colours from `lib/theme/lcd_palette.dart`). Nostalgia is the selling point.

**Words:** change every "Cosmo Strike", also in title, meta, `og:`, JSON-LD, alt texts,
the logo text, the footer and the `mailto:` subjects. Say "formerly Cosmo Strike" once
on each page. Then:
- marketing: "Strike Command" → **All Access** (also the "Command" menu entry, anchor
  and Frontline lane); sold colour "Sector(s)" → **Backlight(s)**; campaign "sectors"
  → areas; "neon terrain" and other old-look words. "Sector Cups", Frontline, Armory,
  Squadron, Commendations and the eight mode names stay.
- marketing: delete "On iPhone the campaign currently has the first 12 levels" and change
  "20+ levels on Android" to "20+ levels": iOS has had them since 3.7.3.
- marketing: add what is new: nine Backlights, keypad / D-pad / joystick / drag, ten
  languages, gentle first levels.
- support: the controls answer only knows drag and D-pad; there are four ways to fly
  (Settings → Controls). Sign-in answers miss Apple (iOS only). Account deletion must say
  that purchase records are kept, and "What data" must mention usage statistics.
  Settings paths: Pilot → Delete Account; Help → Privacy & Ad Choices.

**Links:** the App Store link `.../app/cosmo-strike/id6824382793` keeps working after the
rename (only the ID counts). Terms can now point at
`https://legal.pranta.dev/terms/html?projectName=cosmo_strike` and refunds at
`https://legal.pranta.dev/refund/html?projectName=cosmo_strike`; keep Apple's EULA link
too. Test both links first.

**Timing:** the pages serve both stores. Players on iOS still see the old game until
4.1.0 is live there, so ask the owner whether to deploy at once or with the iOS release.
After deploying, open `/`, `/marketing`, `/support` and `/app-ads.txt`.

## 6. App Store Connect

App ID 6824382793. Texts are drafted, **show them to the owner first**:
- `docs/store/app_store_listing.json`: name, subtitle, keywords in 10 languages.
- `docs/store/play_listing.json`: descriptions. Change the "Google Play" sentence at the
  end; Apple rejects mentions of other stores.
- What's New: `docs/store/release_notes_4.0.0.txt` first (iOS players come from 3.7.3 and
  have never seen the new look), then the boss lines of `release_notes_4.1.0.txt`.
- `docs/store/app_store_listing_3.7.3.json`: the Mac's previous listing. Outdated names,
  but its Apple subscription wording is ready to reuse in every language except German.

1. **Version 4.1.0**, build 35 (`pubspec.yaml`), or a higher build if 35 is taken:

       flutter build ipa --release --export-options-plist=ios/ExportOptions.plist

   Needs the "Apple Distribution" certificate and the "Cosmo Strike" profile. Leave the
   file in its build folder and show the owner the path; they upload or OK it.
2. **App name:** must be unique on the App Store. If "Space Shooter Classic: Retro" is
   taken, ask the owner. Add the languages that are missing.
3. **Keywords:** the drafts come from Google Play research (`docs/store/KEYWORDS.md`).
   Its last two parts say how to repeat it and what is different on the App Store.
   Apple also searches name and subtitle, so don't repeat those words. Check them in
   AppTweak with the App Store selected.
4. **Screenshots** from section 4 per language, iPhone 6.9" and iPad 13", in order.
   Remove every old picture and both preview videos: `app-store-previews/*.mp4` show the
   old game too. Make new videos only if the owner wants them. After uploading, count them:
   Play Console silently dropped pictures when they came too fast.
5. **In-app purchases and subscriptions:** new display names and descriptions from
   `docs/retro/PRODUCTS.md` and `create-play-products.cs` in the API repo. Check Apple's
   shorter limits in the form. Group name: All Access. No ID changes. **Prices: follow
   `docs/PRICES.md`, "App Store steps"** (agreed with the owner 2026-12-31). Changed
   texts may need review; send them with the version. Old `pro_*` stays retired.
6. **URLs:** Marketing `https://cosmostrike.pranta.dev/marketing`, Support
   `https://cosmostrike.pranta.dev/support`, Privacy
   `https://legal.pranta.dev/privacy/html?projectName=cosmo_strike`.
7. **App Privacy answers** must match the privacy policy (section 7).
8. **Review notes:** say it is the same app under a new name with a new original design,
   and that no account is needed. This helps against another 4.3(a) rejection.
9. Ask the owner, then submit version, texts and purchases together.

**After it is live:** check in GA4 (stream iOS) that `level_end`, `ship_lost` and
`screen_view` arrive; new events can take a day to show in reports. Then retry the Liftoff store link
(App ID 6af9ac699c293d5e925b297e); check app-ads.txt in AdMob; update this file and
the "Releasing" part of `CLAUDE.md`.

## 7. Legal pages

Live at `https://legal.pranta.dev/{privacy|terms|refund}/html?projectName=cosmo_strike`,
source in the `privacy-project` repo, `Projects/cosmo_strike/`. Both stores use the
privacy link; the URL did not change.

- **privacy 2.2, terms 1.1, refund 1.1** (2026-12-29): new name, and the privacy text was
  rewritten from what the code really does. They are live only after the owner deploys
  that repo; check the page says "Space Shooter Classic".
- The app bundles the same privacy text as `PRIVACY.md`, version in
  `lib/utils/privacy_policy.dart`. **Keep all three identical.** Build 33 on Google Play
  still has 2.1 inside; from 4.0.1 (34) on it is 2.2, and players who accepted an older
  one are asked to accept again.
- **App Privacy answers** in App Store Connect, from the audited code: name, email,
  user ID, device ID, purchases, gameplay content, product interaction, advertising
  data, coarse country and time zone only, crash and performance data. Linked to the user
  when signed in. Tracking: yes, through ads. Not collected: precise location, contacts,
  photos, audio, payment details. Compare with what is there; show the owner changes.
- No `PrivacyInfo.xcprivacy` was found in `ios/Runner`. If Apple's upload warns about
  it, add one for the app itself.
- Known gap (owner told): deleting an account does not remove its usage statistics rows
  (`telemetry_*` tables). The policy says so; if the server is fixed, change the policy.
