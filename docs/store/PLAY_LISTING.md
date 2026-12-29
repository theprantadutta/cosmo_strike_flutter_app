# Google Play listing (source of truth)

Edit here first, then paste into Play Console → Grow users → Store presence →
Store listings → Default listing. Keep every claim true to the current build
(see CLAUDE.md "Identity" — never Snake Classic wording).

## App name (max 30) — 27
Cosmo Strike: Space Shooter

The in-app name stays "Cosmo Strike". The suffix is the strongest search
signal Play gives us ("space shooter" is the genre people type).

## Short description (max 80) — 79
Arcade space shooter: graze bullets, chain kills, topple bosses. Plays offline.

## Full description (max 4000)

Cosmo Strike is an arcade space shooter built around one idea: fly close, chain hard and never stop firing. A landscape shoot 'em up with handcrafted levels, telegraphed boss fights and a daily run you can master.

A HANDCRAFTED CAMPAIGN
Over 20 choreographed levels across a chain of alien biomes. Later biomes download free as you advance, then play offline. Enemy formations sweep in on scripted paths, terrain corridors squeeze shut around you, and every level ends in a multi-phase boss fight where each attack is telegraphed before it lands.

CLOSE-RANGE COMBAT
• Kill chains drive a ×1–×4 score multiplier
• Graze bullets at point-blank range to charge Overdrive
• Trigger Overdrive for a 5-second piercing beam that melts enemy fire
• Wipe out whole formations for bonus score and pickups
• Draft one of three upgrades after every level clear

8 FLIGHT MODES
Sortie, Cruise, Afterburn, Swarm, Holdout, Blitz, Overload and Knife Edge each change the rules, from a relaxed Cruise to one-hit Knife Edge runs.

A REASON TO FLY EVERY DAY
• Daily Directives: clear all 3 for a bonus and keep your streak alive
• Daily Run: one seeded run per day, the same for every pilot
• Weekly Ops, Sector Cups and the Frontline season track
• 72 Commendations and global, weekly and squadron Standings

THE HANGAR
Spend credits on permanent ship upgrades and unlock new frames as you clear the campaign.

MAKE THE SHIP YOURS
Paint your hull with Liveries, fit engine Exhausts and recolour the battlefield with Sectors.

PLAY ANYWHERE
Fully playable offline, smooth 60 FPS on everyday phones and tablets. Progress saves on your device and syncs to the cloud when you sign in.

Free to play, with optional in-app purchases and an optional Strike Command subscription (monthly or annual): no ads, every Livery, Exhaust and Sector, 1.5× credits and the Frontline Command lane. Subscriptions renew automatically unless cancelled, and can be managed in Google Play.

Lock in, pilot. The stars are waiting.

**Level count:** say "over 20 levels", never the exact number, so a new level
pack does not mean editing nine languages. Raise it to the next round number
(40, 60...) once that many are live.

## Screenshots
New design since 2026-12-27, not uploaded yet. How to take and render them:
`docs/store/SCREENSHOTS.md`. Upload `play-store-screenshots/phone`, `tablet-7in`
and `tablet-10in` (8 each, in file order) and
`play-store-screenshots/feature-graphic-1024x500.png`, together with the new name.

## Translations
Live since 2026-12-11 (sent for review that day): ar, hi-IN, id, pt-BR,
es-419, tr-TR, vi, ru-RU. The text is in `play_listing_translations.json`
(hand-translated, not Play's machine translation; game names such as modes,
Overdrive, Strike Command stay in English like the app, and each ends with a
"the game is in English" note). Play Console has no machine-translate
button on the listing any more, only an AI file import. To change the
English text, update every language too. Graphics fall back to the default
(English) ones. Declared "Don't label assets" in the AI asset declaration
(owner's choice).

## App icon
**New icon, 2026-12-24 (owner's pick F):** the in-game silver ship in front of
the prism sun, `assets/branding/icon-512.png`, drawn by
`tools/marketing/render_logo_options.py --export`. The launcher, splash and
in-app mark are the same drawing. The measuring below restarts from the day it
goes live on Play.

Before that, from 2026-12-11: the player's ship diving up-right with twin lasers on
violet (concept A in `marketing/icon-options/`, drawn by
`tools/marketing/render_icon_options.py`; `--export` writes the store icon
and every launcher layer into `assets/branding/`). It replaced the rocket on
near-black, which vanished at search-result size.
**Measure it:** before the change (28 days to 2026-12-10), 4.2K store
impressions → 73 listing visitors (1.7%). Compare impressions → visitors
for the 4 weeks after the new icon goes live (Play Console → Grow users →
Store performance). The launcher icon ships in 3.7.1+30.
