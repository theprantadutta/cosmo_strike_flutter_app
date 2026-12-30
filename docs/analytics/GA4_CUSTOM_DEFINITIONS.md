# GA4 custom definitions to register

**Status: the lists below up to "Added 2026-12-30" were registered on 2026-11-23** in property 539679562 (16 event
dimensions, 5 user dimensions, 5 event metrics). Reports only show data from
that date on. Add any new parameter here first, then register it the same way.

GA4 only shows a custom event parameter or user property in reports after it
is registered (Admin → Data display → Custom definitions), and only from the
day it was registered. Register everything below once, in the Cosmo Strike
property. "Dimension" = text/categorical, "Metric" = a number GA4 should sum or
average (pick the unit shown).

GA4 limits: 50 event-scoped custom dimensions, 50 event-scoped metrics and 25
user-scoped dimensions per property. A parameter name is registered once and
then works for every event that sends it (e.g. `run_number` on `game_over`,
`game_abandoned` and `revive_offer`).

Code: `lib/services/analytics/` (`AnalyticsFacade` typed wrappers,
`AnalyticsParams`, `RunSession`, `PushOpenTracker`).

## Event-scoped dimensions

| Parameter | Description | Sent on |
|---|---|---|
| `game_mode` | Mode the run was played in (`sortie`, `cruise`, `blitz`, ...: `GameMode.wireName`). | `game_started`, `game_over`, `game_abandoned`, `first_game_started` |
| `end_trigger` | How the run ended: `death` / `time` (Blitz clock) / `victory` / `quit`. | `game_over`, `game_abandoned` |
| `run_number` | Lifetime run number on this install (1 = first run ever), from `FirstRunService.gamesStarted` at run start. Register as a dimension so funnels can split run 1 / 2 / 3. | `game_over`, `game_abandoned`, `revive_offer`, `onboarding_run_ended` |
| `onboarding` | 1 when the run was one of the install's first 3 runs, else 0. | `game_over`, `game_abandoned` |
| `victory` | 1 when the whole campaign was cleared. | `game_over` |
| `outcome` | How the revive offer ended: `ad` / `coins` / `free` / `declined` / `timeout` / `skipped_onboarding`. (Also used by `onboarding_run_ended` and `rewarded_result`.) | `revive_offer` |
| `control_scheme` | Steering scheme selected for the run (`ControlScheme` name: `drag` / `dpad` / `joystick` / `keypad`). | `first_input` |
| `input` | What the first touch was: `drag` / `dpad` / `tap`. | `first_input` |
| `push_type` | Tapped notification's payload `type` (e.g. `comeback_reminder`, server push types); falls back to `action`, `route`, then `fcm` / `local`. | `push_opened` |
| `source` | Notification channel: `fcm` (push) or `local` (scheduled on device). On `earn_virtual_currency`: the `CoinEarningSource` name. | `push_opened`, `earn_virtual_currency` |
| `cold_start` | 1 when the tap launched the app from a killed state (local notifications only for now). | `push_opened` |
| `placement` | Where a notification permission ask happened: `home_soft_ask`, `settings`, `new_best` (game-over ask, once wired). (Also used by `rewarded_result`.) | `notification_permission` |
| `result` | Step of the permission ask: `soft_shown` / `soft_declined` / `already_enabled` / `granted` / `denied` / `settings_opened`. On `play_update`: Play's `AppUpdateResult` (`success` / `userDeniedUpdate` / `inAppUpdateFailed`) or `error` for `immediate_result`, `home` for `auto_completed`. | `notification_permission`, `play_update` |
| `stage` | Step of the Play in-app update flow: `offered` (our dialog on screen) / `accepted` / `snoozed` / `urgent` (priority >= 4, blocking flow unasked) / `flexible_fallback` / `immediate_result` / `auto_completed` (finished download installed at launch on Home). | `play_update` |
| `kind` | Kind of goal on the game-over "Next up" strip (values set by that feature, e.g. `daily`, `level`, `streak`). | `next_goal_shown`, `next_goal_tapped` |
| `trigger` | Moment that requested the store review sheet: `levelCleared` / `newHighScore` / `victory` / `manual`. | `review_requested` |

## Event-scoped metrics

| Parameter | Unit | Description | Sent on |
|---|---|---|---|
| `score` | Standard | Run score. | `game_over`, `game_abandoned` |
| `duration_seconds` | Seconds | Run length. | `game_over`, `game_abandoned`, `onboarding_run_ended` |
| `stage_reached` | Standard | Furthest campaign level reached. | `game_over`, `game_abandoned` |
| `levels_cleared` | Standard | Levels cleared in the run. | `game_over`, `game_abandoned` |
| `seconds_since_run_start` | Seconds | Seconds from the run screen opening to the first steer/tap (install's first run only). | `first_input` |

## User-scoped dimensions

| User property | Description |
|---|---|
| `install_week` | ISO year-week of the install (`2026-W48`), from `FirstRunService.installedAt` (device-only). Install cohort for every report. Set on every launch. |
| `onboarding_done` | 1 once the install has started 3 runs, else 0. |
| `test_device` | 1 on our own test devices (hidden switch: About & Credits → tap the version chip 7 times). Collection is also switched off on those devices, so this mainly marks anything sent before the switch flipped. Use it as an exclusion filter. |

`auth_method` and `is_premium` already exist; register them as user-scoped
dimensions too if they are not yet.

## New events (for reference)

`revive_offer`, `first_input`, `push_opened`, `notification_permission`,
`next_goal_shown`, `next_goal_tapped`, `game_abandoned`, `play_update`. Mark none of them as
key events except, optionally, `push_opened`.

## Added 2026-12-30

"From" says which builds send it: *live* = already sent by 4.0.0, *next* =
only from the first build after 4.0.0 (33).

### Event-scoped dimensions

| Parameter | Description | Sent on | From |
|---|---|---|---|
| `level` | Campaign level; on `level_up` the pilot rank. | `level_start`, `level_end`, `ship_lost`, `level_up` | next |
| `success` | 1 = level cleared, 0 = the run ended on it. | `level_end` | next |
| `wave` | Wave of the level reached. | `level_end`, `ship_lost` | next |
| `cause` | What landed the last hit (`HitCause`): `shot` / `mortar` / `laser` / `ram` / `bossRam` / `terrain`. | `ship_lost` | next |
| `boss_fight` | 1 when a boss was on screen. | `ship_lost` | next |
| `no_hit` | 1 when the level was cleared without a hit. | `level_end` | next |
| `challenge_type` | `ChallengeType` name of the completed directive. | `daily_challenge_completed` | next |
| `spent_on` | Item (or category) credits went to. | `spend_virtual_currency` | next |
| `setting_value` | New value of a setting (4.0.0 sent it as `value`). | `setting_changed` | next |
| `achievement_id` | Achievement unlocked. | `unlock_achievement` | next |
| `setting_name` | Which setting changed. | `setting_changed` | live |
| `start_level` | Level the run started on. | `game_started` | live |
| `step` | First-run step. | `onboarding_step_shown`, `onboarding_step_completed` | live |
| `eased` | 1 when the first-run help was on. | `onboarding_run_ended` | live |
| `power_up_type` | Power-up used. | `power_up_used` | live |
| `tab_name` | Store tab. | `store_tab_viewed` | live |
| `product_id` | Store product. | `purchase_*` | live |
| `error_code` | Why a purchase failed. | `purchase_failed` | live |
| `theme_name` | Backlight theme. | `theme_selected` | live |
| `cosmetic_type`, `cosmetic_id` | Cosmetic equipped. | `cosmetic_equipped` | live |
| `ad_format` | Ad format. | `ad_load`, `ad_revenue` | live |
| `type` | Leaderboard opened. | `leaderboard_viewed` | live |

`end_trigger` is also sent on `level_end`, where it can be `cleared`.

### Event-scoped metrics

| Parameter | Unit | Description | Sent on | From |
|---|---|---|---|---|
| `level_seconds` | Seconds | Time spent in the level. | `level_end` | next |
| `enemies_killed` | Standard | Kills in the run. | `game_over` | live |
| `max_combo` | Standard | Longest kill chain. | `game_over` | live |
| `level_reached` | Standard | Level a first run ended on. | `onboarding_run_ended` | live |
| `seconds_since_install` | Seconds | Install to first / second run. | `first_game_started`, `second_game_started` | live |
| `seconds_since_first_game` | Seconds | First run to second run. | `second_game_started` | live |
| `requests`, `filled`, `failed` | Standard | Ad requests and how they went. | `ad_load` | live |

`value` (credits earned / spent, ad revenue) is GA4's built-in "Event value".

### User-scoped dimensions (all from the next build)

| User property | Description |
|---|---|
| `game_language` | Language the game is shown in. |
| `controls` | Chosen `ControlScheme`. |
| `backlight` | Equipped colour theme. |
| `furthest_level` | Highest campaign level cleared (0 = none). |

`is_premium` is now also set to `false`; up to 4.0.0 it was only ever `true`.

### Which report answers what

- **Which level is too hard:** `level_end` by `level` and `success`.
- **What kills players:** `ship_lost` by `level`, `cause`, `boss_fight`.
- **Where first-timers leave:** `onboarding_step_shown` by `step`, then
  `level_end` with `run_number` = 1.
- **Is the credit economy balanced:** `earn_virtual_currency` by `source`
  against `spend_virtual_currency` by `spent_on`.

Dropped because nothing ever sent them: `game_paused`, `game_resumed`,
`multiplayer_*`, `replay_shared`.

`screen_view` was only sent for the loading screen up to 4.0.0 (the other pages had
no name). From the next build it is sent for every screen.
