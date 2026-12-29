# Google Play listing

**The text lives in `play_listing.json`** (name, short and full description in
English + 9 languages). Edit it there, then from `../cosmo-strike-dotnet-api`:

```
dotnet run update-play-listing.cs               # show live vs ours, sends nothing
dotnet run update-play-listing.cs -- --check    # full rehearsal, then discarded
dotnet run update-play-listing.cs -- --apply    # saved in Play Console, not sent for review
dotnet run create-play-products.cs -- --names-only --apply   # product names only, no prices
```

Ask the owner before `--apply`. Product renames go live at once, without review.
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
shared. AI asset declaration: "Don't label assets" (owner's choice, 2026-12-11).

Promo video: none. The script removes the old one (youtube NKdrEPGd8HQ), which
shows the pre-redesign game. Put a new one in `play_listing.json` as `"_video"`.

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
