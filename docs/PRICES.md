# Prices

Agreed with the owner on 2026-12-31: lower prices everywhere, and three country
groups. Product IDs and what each product gives did not change.

| | State |
|---|---|
| Google Play | **Done 2026-12-31**, by hand in Play Console: 32 one-time products and both subscriptions |
| App Store | **To do on the Mac**, by hand in App Store Connect (steps below) |

The app always shows the store's own price. The numbers in the code (`premium_cosmetics.dart`,
`ship_coins.dart`, `strike_command_offer.dart`, `store_screen.dart`,
`tournament_detail_screen.dart`) only show until the store answers: keep them at the full price.

## Price list (USD)

| Product (`com.pranta.cosmostrike.` + ID) | Full | 60% group | 40% group |
|---|---|---|---|
| `command_monthly` | 1.99 | 1.19 | 0.79 |
| `command_annual` | 9.99 | 5.99 | 3.99 |
| `credits_cache` | 0.99 | 0.59 | 0.39 |
| `credits_crate` | 2.99 | 1.79 | 1.19 |
| `credits_vault` | 5.99 | 3.59 | 2.39 |
| `credits_reserve` | 9.99 | 5.99 | 3.99 |
| `livery_aurum`, `livery_vanta`, `livery_redline` | 0.99 | 0.59 | 0.39 |
| `livery_glacier`, `livery_ionic`, `livery_solstice` | 1.49 | 0.89 | 0.59 |
| `livery_viridian`, `livery_prism` | 1.99 | 1.19 | 0.79 |
| `exhaust_ion` | 0.49 | 0.29 | 0.19 |
| `exhaust_plasma`, `exhaust_ember` | 0.99 | 0.59 | 0.39 |
| `exhaust_comet`, `exhaust_pulse` | 1.49 | 0.89 | 0.59 |
| `exhaust_quantum`, `exhaust_nova` | 1.99 | 1.19 | 0.79 |
| `sector_aurora`, `sector_solar`, `sector_abyss`, `sector_ion`, `sector_crimson` | 0.99 | 0.59 | 0.39 |
| `sector_atlas` (all backlights) | 2.99 | 1.79 | 1.19 |
| `kit_recruit` | 1.99 | 1.19 | 0.79 |
| `kit_vanguard` | 4.99 | 2.99 | 1.99 |
| `kit_flagship` | 7.99 | 4.79 | 3.19 |
| `cup_scout` | 0.49 | 0.29 | 0.19 |
| `cup_strike` | 0.99 | 0.59 | 0.39 |
| `cup_ace` | 1.99 | 1.19 | 0.79 |
| `cup_ace_trio` | 4.99 | 2.99 | 1.99 |
| `cup_squadron` | 9.99 | 5.99 | 3.99 |

## Country groups

Every country not listed pays the full price, new countries too.

**60%:** Albania, Argentina, Armenia, Azerbaijan, Belarus, Belize, Bosnia & Herzegovina,
Botswana, Brazil, Bulgaria, Chile, Colombia, Costa Rica, Dominica, Dominican Republic,
Ecuador, El Salvador, Fiji, Gabon, Georgia, Grenada, Guatemala, Hungary, Jamaica, Jordan,
Kazakhstan, Malaysia, Maldives, Mauritius, Mexico, Moldova, Namibia, North Macedonia,
Panama, Paraguay, Peru, Poland, Romania, Russia, Serbia, South Africa, St. Lucia,
Suriname, Thailand, Türkiye, Uruguay.

**40%:** Algeria, Angola, Bangladesh, Benin, Bolivia, Burkina Faso, Cambodia, Cameroon,
Cape Verde, Central African Republic, Chad, Comoros, Congo (both), Côte d'Ivoire, Djibouti,
Egypt, Eritrea, Ethiopia, Gambia, Ghana, Guinea, Guinea-Bissau, Haiti, Honduras, India,
Indonesia, Iraq, Kenya, Kyrgyzstan, Laos, Lebanon, Liberia, Libya, Mali, Micronesia,
Mongolia, Morocco, Mozambique, Myanmar, Nepal, Nicaragua, Niger, Nigeria, Pakistan, Papua
New Guinea, Philippines, Rwanda, Samoa, Senegal, Sierra Leone, Solomon Islands, Somalia,
Sri Lanka, Tajikistan, Tanzania, Togo, Tonga, Tunisia, Turkmenistan, Uganda, Ukraine,
Uzbekistan, Vanuatu, Venezuela, Vietnam, Yemen, Zambia, Zimbabwe.

## App Store steps (by hand in Chrome, the owner signs in)

1. Only change products that exist there; list any that are missing for the owner.
2. For each in-app purchase: change the price with the United States as the base at the
   full price, let Apple fill in the rest, then change the countries of the two groups.
   Apple sells in fewer countries than Google: skip the ones it doesn't have.
3. Apple has fixed price points. If one is missing, take the nearest **lower** one and
   write it down here.
4. Subscriptions: do the same for both plans, for new subscribers. Nobody was subscribed
   in November 2026; if someone is now, ask the owner before touching their price. Keep
   the free trials (3 days monthly, 7 days annual).
5. Look at one product per group afterwards (US, Brazil, India) and update the table on top.

## Changing Google Play prices again

Play Console → Monetize → product → purchase option `buy` → Set prices → Bulk edit pricing.
Set all countries to the full price first, then the two groups, then save. **Don't run
`create-play-products.cs` in the API repo**: it puts plain currency conversions back.
