# Translating the game

Texts come numbered from `merge.py split` (see its header); `merge.py merge` builds
`assets/l10n/<code>.json`.

The game is a retro phone-LCD space shooter. Write as a native game writer would:
short, warm, informal (du / tú / você / kamu / sen / bạn / ты / तुम / أنت). Not word for word.

- **Length matters more than anything.** Buttons, tabs, chips, labels (1-3 words) sit in
  small boxes: aim for the English length, at most 1.3x. Pick the shorter word.
- Keep every `{hole}` exactly, move it where the sentence needs it. No hole added or lost.
- Number + noun: `{n} runs` is always more than one. In Russian and Arabic write it so any
  number fits ("Вылеты: {n}").
- Stay in English, Latin letters: Space Shooter Classic, All Access, Overdrive, Daily Run,
  Frontline, and the modes (Sortie, Cruise, Afterburn, Swarm, Holdout, Blitz, Overload,
  Knife Edge).
- Translate: Hangar, Armory (the shop), Campaign, Directives (daily missions), Weekly Ops
  (weekly missions), Standings (leaderboard), Commendations (medals), Squadron (friends),
  Pilot File (profile), Service Record (statistics), Briefing, Credits (the game's money),
  Backlight (the screen's light), Livery (hull pattern), Exhaust (engine trail), Cup,
  Settings, all sentences, ship parts, upgrades, medals' names, backlight / livery /
  exhaust / kit names.
- One English term = one translation everywhere. Fix your term list first.
- "Fly", "run", "sortie" = one play of the game. "Graze" = pass very close to a bullet.
  "Chain" = kills in a row. "Wipe" = a whole enemy formation destroyed. "Draft" = choose
  one of three upgrades. "Hull" = the ship's body. "Telegraph" = the warning before an attack.
- Text pieces that form one headline (keys ending in a space or `\n`) keep that ending.
- No em dash. No quotes around names. Keep `\n`, `·`, `×`, `→` and digits (Western digits).
- Capitals: normal sentence case; the app upper-cases labels itself.
- An English text in ALL CAPITALS stays in all capitals (Russian forgot 191 of them).
