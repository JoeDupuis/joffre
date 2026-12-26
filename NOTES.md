# Joffre · astra

Start with `tmp/run/r bin/rails server -b 127.0.0.1 -p 3900` and open <http://127.0.0.1:3900>. The local players from `tmp/run/r bin/rails db:seed` are ready. Choose the password link for the player buttons.

I kept the rules, optional variants, four seats and bot strategies. The illustrated deck, Jost and Yellowtail (SIL OFL, licences in `app/assets/fonts`) came with Joffre. No external assets or dependencies added.

## Play log

I played through the original in French and English at phone and desktop sizes. Centre taps hit neighbouring cards, development buttons covered the controls, and a new player had to find the bots well below the first screen.

1. **Clear improvement.** Larger numbers and point values with separate tap targets worked through all eight plays at 360 px. The fan was easier to follow than two rows. Development tools no longer cover the table. Sign out in Settings.

Screenshots are in `tmp/shots`. Tests use `PARALLEL_WORKERS=1 tmp/run/r bin/rails test` because the sandbox blocks the parallel test socket.
