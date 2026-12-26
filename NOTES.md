# Joffre · astra

Run `tmp/run/r bin/rails server -b 127.0.0.1 -p 3900` and open <http://127.0.0.1:3900>. Players from `tmp/run/r bin/rails db:seed` are ready. **Play with bots** uses Test User locally. **Play with friends** lets each browser choose a seeded profile. Sign out in Settings.

All rules, variants, four seats and bot strategies are intact. Quick play uses 41 points with no timer and leaves custom settings alone. The illustrated deck, Jost and Yellowtail (SIL OFL, licences in `app/assets/fonts`) came with Joffre. I drew the landscapes, portraits, icons and textures for this project. No outside assets or libraries added.

## Play log

I played the original in both languages on phones and computers. Centre taps hit neighbours and getting to the bots took a trip through sign-in, game creation and a long lobby.

1. **Better.** Larger numbers, visible point values and separate tap targets worked for eight plays at 360 px. One fan was easier to follow than two rows.
2. **Better.** The illustrated welcome puts the goal, rules and both play options in reach. One tap now starts an untimed game.
3. **Better.** Felt, portraits and a partner label clarified the seats. Score and Hand stay distinct. Four browsers confirmed replay now credits a matching bid to the dealer.
4. **Better.** Two playable tricks teach following suit, trump and the special zeros. Mistakes earn hints. Finishing leads straight to a real game.
5. **Better.** Suit prompts and bidding help clarified the next move. Winners no longer cover cards. Tap the previous trick for order and points unless the host disabled review.
6. **Better.** The tally separates points taken from the score change and keeps the next deal out of reach. I checked seven hands, a countdown, negative totals and two rematches.
7. **Better.** An editable table name removes a required typing step. The preview shows the actual rules. Three guests joined by link, pasted link and typed code. Menus now leave room for larger text.

Screenshots in `tmp/shots`. I use `PARALLEL_WORKERS=1 tmp/run/r bin/rails test` in the sandbox. Browser tests isolate temporary profiles and simulate passkey availability for virtual authenticators because the supplied test browser lacks those checks.
