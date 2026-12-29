# Store keywords

What people really type into Google Play, checked per country on 2026-12-29. The
names, short and full descriptions in `play_listing.json` use these words.

## Tools
| Tool | Use |
|---|---|
| [AppTweak Keyword Suggest](https://www.apptweak.com/en/free-tools/keyword-auto-suggestions) | **Best.** No account. Real Google Play suggestions per country and language. Wait about 30 s between searches: when rushed it wrongly says "No suggestions". |
| AppBrain, `https://www.appbrain.com/keyword-search?q=<word>&country=<cc>` | No account. Top apps for a word, how hard it is, related searches. A new word takes 8 s or more to load. |
| ASOTools (asotools.io) | One free search, then a paid trial. Volume numbers were blank. |
| ASOMobile | Needs a free account; not used. |
| "ASO Lab" | Not found. |

None of the free tools gave search volumes. A suggestion only proves that people
type it, not how many.

## What we found
| Market | Words |
|---|---|
| USA | space shooter classic / offline / retro / pixel / old; retro space shooter (medium, small rivals); retro games (easy); space games offline. "old phone games" is hard, and mostly people looking for a brand |
| Brazil | jogo de nave clássico / antigo / retro / pixel / sem internet / offline / espacial; jogo de navinha antigo |
| Mexico | juegos de naves espaciales / antiguos / sin internet / arcade / de los 90 / retro |
| Indonesia | game tembak pesawat offline; game jadul untuk nostalgia offline; game pesawat luar angkasa |
| Turkey | uzay savaşı oyunu; uzay gemisi oyunu; eski tuşlu telefon oyunları |
| Vietnam | bắn máy bay (+ offline, không gian, cổ điển). Not "bắn phi thuyền": it shows boat games |
| Russia | космический шутер без интернета; космические стрелялки |
| Arabic | لعبة فضاء بدون نت; العاب قديمة بدون نت; طائرات فضاء |
| Germany | weltraum shooter; weltraum spiele; retro spiele |
| India | space shooter games offline; old keypad phone games; पुराना गेम |

## Rules
- Search in the language and country of the listing. A translated English keyword
  is often not what people type there (see Vietnam).
- Name up to 30 characters, short description up to 80. Put the strongest word in
  the name, the next ones in the short description, the rest in normal sentences.
- No other game's or phone maker's name, no word lists, no claim that isn't true.
- Measure: compare store impressions and visitors for the 4 weeks after the listing
  goes live with the 4 weeks before (Play Console → Grow users → Store performance).

## How to do it again, step by step
1. Write 5-10 starting words per market, the way a player there would say it: the kind of
   game, "old phone", "offline", "retro". Ask what they'd type, don't translate.
2. Put each into AppTweak with that country, language and store. Write down the suggestions
   that fit this game; put good ones back in as new starting words, two rounds are enough.
3. Look the best ones up in AppBrain (Google Play only): are the top apps the same kind of
   game? If not, the word means something else there. Prefer words with small rivals.
4. Sort: strongest word in the name, next in the second line, the rest in the text.
5. Read it out loud. It must be a sentence a player enjoys, not a word list.
6. Add new findings to the table above, with the date.

## App Store: what is different
The words above come from **Google Play only**. Before entering the drafts in
`app_store_listing.json`, check them again for the App Store:
- In AppTweak choose the App Store and the country. Or type the word into the App Store's
  own search on a device set to that country and read its suggestions.
- Apple has a hidden keyword field: 100 characters per language, commas, no spaces after
  them. Name 30, subtitle 30.
- Don't repeat a word that is already in the name or subtitle, and use no other app's name.
- Unlike on Google Play, the description is not where to place keywords. Write it for people.
- Every language has its own name, subtitle and keywords. Hindi, Arabic and Vietnamese
  letters count too: check the counter in the form.
- Measure in App Store Connect, Analytics: impressions and product page views from App Store
  search, 4 weeks before against 4 weeks after.
