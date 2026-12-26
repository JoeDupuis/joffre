# Joffre · astra

**Kept as a backup for a possible redesign. Do not merge or deploy.** Of interest: the lake scene and the visual style (`river.svg`, `shore.svg`, `grain.svg`, `marks.svg`, `welcome.css`, `hero.css`). The last commit is an unfinished stage: the "Resume game" home page and the clearer game list. The commit before it is the last finished version.

`tmp/run/r` below only set up Ruby on the computer where this was made. Elsewhere, leave it out: `bin/rails db:prepare db:seed`, then `bin/rails server`.

Start with `tmp/run/r bin/rails server -b 127.0.0.1 -p 3900` and open <http://127.0.0.1:3900>. The profiles from `tmp/run/r bin/rails db:seed` are ready. **Play with bots** uses Test User locally. **Play with friends** lets each browser choose a profile. Sign out in Settings.

The rules and variants are unchanged. Quick play uses 41 points and no timer, separate from custom games. The illustrated deck and both fonts came with Joffre (Jost and Yellowtail, SIL OFL in `app/assets/fonts`). I drew the scenery, portraits, icons and textures here. No outside assets or libraries added.

## Play log

I played the original in French and English on phones and computers. Centre taps hit neighbouring cards. Getting to the first deal meant signing in, naming a game and searching the lobby for bots.

1. **Better.** Eight accurate taps at 360 px. The single fan fits larger numbers and visible point values.
2. **Better.** An illustrated welcome explains the goal and deals an untimed game in one tap.
3. **Better.** Felt, portraits, the partner label and separate Hand and Score columns clarified the table. Replay now credits a matching bid to the dealer.
4. **Better.** Two playable tricks teach following suit, trump and the special zeros. Mistakes earn hints.
5. **Better.** Suit prompts and bid help clarify the next move. Winners leave the cards visible. Previous tricks explain the points when review is allowed.
6. **Better.** Tallies separate points taken from score changes. Verified negative totals, timed play, seven hands and two rematches.
7. **Better.** Editable default names save typing. The rules preview matches the invitation. Three guests joined by link, pasted link and typed code.
8. **Better.** Resume restored the same eight cards in both languages. The list distinguishes bids and plays. Each seat saw its own score first.

Screenshots in `tmp/shots`. In the sandbox use `PARALLEL_WORKERS=1 tmp/run/r bin/rails test`. Browser tests isolate temporary profiles and simulate passkey availability for virtual authenticators because the supplied browser lacks those checks.
