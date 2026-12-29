# Google Play listing

**The text lives in `play_listing.json`** (name, short and full description in
English + 9 languages). Edit it there first, then **type it into Play Console by hand
through Claude in Chrome. No scripts, no API, no "Import a file", no Managed
publishing** (owner, 2026-12-29). Keywords per country: `KEYWORDS.md`.

1. Grow users → Store presence → Store listings → Default store listing. Per language:
   three texts, then 8 phone, 8 seven-inch and 8 ten-inch pictures, then Save as draft.
2. Upload pictures one at a time and in order. Wait 15 s after the first and 8-10 s after
   the others, or Play silently drops one (nearly always the second). Check "8 of 8".
3. After about four languages reload in a new tab: the page gets heavy and freezes.
4. New language: language menu → Manage languages.
5. Next → AI asset declaration → Save. Then Publishing overview → submit, together with
   the release.

Product names and descriptions (Monetize with Play) are typed by hand too; the texts are
in `create-play-products.cs` in the API repo. They go live at once, without review. Keep
descriptions at 50 characters or more, or Google won't promote the product.

**Release order:** the new listing must go live together with the first Space
Shooter Classic build. Before that, the store would show a game people don't get.

## Rules for the text
- Lead with the feeling (the old phone, big pixels, the glowing screen). That is
  the selling point.
- Every claim must be true of the current build. Never Snake Classic wording, no
  other game's or phone maker's name.
- Say "over 20 levels", never the exact number, so a new level pack does not mean
  editing nine languages. Raise it to the next round number (40, 60...) once that
  many are live.
- Change every language together. Hand-translated. The game speaks these languages
  too (`docs/L10N.md`), so call things what the game calls them in that language.

## Graphics
`docs/store/SCREENSHOTS.md` says how to take and render them. **Every language has
its own screenshots, with the game itself in that language** (owner, Dec 2026):
never a translated headline over an English screen. Icon and feature graphic are
shared. AI asset declaration: "Don't label assets"
(owner's choice, 2026-12-11 and 2026-12-24).

Promo video: none. The old one (youtube NKdrEPGd8HQ) showed the pre-redesign game and
was taken out of the listing.

## App icon
**Current, from the retro redesign:** the "Twin Engine" logo,
`assets/branding/icon-512.png`. The notes below are the earlier icons, kept for the
numbers.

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
