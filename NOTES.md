# Joffre · astra

Start with `tmp/run/r bin/rails server -b 127.0.0.1 -p 3900` and open <http://127.0.0.1:3900>. The players from `tmp/run/r bin/rails db:seed` are ready. **Play with bots** uses Test User locally. **Play with friends** lets each browser choose a seeded profile. Sign out in Settings.

I kept all rules, variants, four seats and bot strategies. Quick play uses the usual 41-point target with no timer and leaves your custom game settings alone. The illustrated deck, Jost and Yellowtail (SIL OFL, licences in `app/assets/fonts`) came with Joffre. I drew the river scene, bot portraits, icons and textures for this project. No outside assets or libraries added.

## Play log

I played the original in both languages on phones and computers. Centre taps hit neighbours and finding the bots took a trip through sign-in, game creation and a long lobby.

1. **Better.** Larger numbers, visible point values and separate tap targets worked through all eight plays at 360 px. The fan was easier to follow than two rows. Development controls no longer cover the table.
2. **Better.** One tap now starts an untimed hand. The illustrated welcome explains the goal, puts both play options in reach and links to the rules. I played from here to the next deal in French and English.
3. **Better.** The felt, partner label and portraits made each seat easy to find. Separate Score and Hand columns stayed legible during play. Four browsers confirmed the dealer’s matching bid is now credited correctly in replay.
4. **Better.** Two playable tricks now teach following suit, trump and both special zeros. A mistaken play earns a hint, and finishing leads straight to a real game. A side-by-side lesson fits a phone turned sideways.
5. **Better.** Suit prompts and bidding help made the next move clearer. Trick winners no longer cover the cards. Tap the previous trick for the play order, winner and points. I checked that hidden tricks stay hidden with all four house rules on.

Screenshots in `tmp/shots`. I use `PARALLEL_WORKERS=1 tmp/run/r bin/rails test` for the sandbox. Browser tests isolate each player's temporary profile and simulate passkey availability for virtual authenticators because the supplied test browser lacks those checks.
