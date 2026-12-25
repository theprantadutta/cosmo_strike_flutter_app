# Level packs (levels 13 and up)

Levels 1-12 ship inside the app. Every later area (3 levels, its ground,
obstacle, boss and skies) is one JSON file the app downloads from the API.
Packs hold data and pictures only, never code.

## Add an area

1. Check that players get that far first (owner's rule: no levels past 24
   unless real players pass level 20).
2. In `build_packs.py` add an area and append it to `AREAS`. The order is the
   campaign order: never reorder or insert.
3. New looks go in `art.py` (`ground`, `obstacle`, `boss`).
4. `python tools/level_packs/build_packs.py`
5. `flutter test test/level_pack_test.dart test/backdrop_test.dart` reads every
   pack with the app's own reader and plays every level to the boss kill. Look at
   the levels with `LEVEL_PREVIEW=<folder> flutter test test/level_preview_test.dart`.
6. `python tools/level_packs/build_packs.py --publish` copies the files to the API
   repo (`wwwroot/public/level-packs/`). They go live when the API is deployed.

Changing a published area: raise its `version`; players get the new file.

## Rules

- A pack may only use enemies, attacks, landmarks and ridges the installed app
  knows. Anything new needs an app update, `LevelPack.engineVersion` + 1, and
  that number as the pack's `engine`; older apps then skip the pack.
- The campaign holds up to 100 levels (`CampaignCatalog.maxStageId`, same limit
  in the API).

## Try it on a device

    python -m http.server 8799 --bind 127.0.0.1 --directory level_packs
    adb reverse tcp:8799 tcp:8799
    flutter build apk --release --dart-define=COSMO_LEVEL_PACKS_URL=http://127.0.0.1:8799

Never ship a build with that define.
