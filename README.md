# Joffre

An online table for Joffre, the French Canadian version of the card game Kaiser. Four players, two teams, 32 cards. Play live together or one move at a time, with alerts when it is your turn. Available in English and French.

## Stack

Rails with SQLite, Solid Queue, Solid Cable and Solid Cache, Hotwire (Turbo and Stimulus) and plain CSS. No build step.

## Development

```sh
bin/setup
bin/dev
```

Photos are resized outside Rails, in a separate process. To add one in development, run this next to `bin/dev` (it needs libvips):

```sh
bin/photo_cell
```

Checks to run before opening a pull request:

```sh
bin/rails test
bin/rails test:system
bundle exec rubocop -A
bin/brakeman --no-pager
```

System tests drive headless Chrome. Run them separately from the unit tests.

## Where things are

- `app/models/game.rb`: the rules, from bidding to scoring
- `app/models/bot.rb` and `app/models/bot`: the bots. A bot sees only what a player in its seat would see, imagines many ways the hidden cards could be dealt, plays each one out and picks what does best on average
- `app/models/game_table.rb`: what one player sees at the table
- `app/models/move.rb` and `app/models/replay.rb`: the history used to show moves one at a time
- `app/views/games/table`: the table
- `config/locales`: English and French text

## Turn alerts

Alerts use web push and need VAPID keys. Create a pair with:

```sh
bin/rails runner 'key = WebPush.generate_key; puts key.public_key, key.private_key'
```

Put them in the Rails credentials (`bin/rails credentials:edit`) under `vapid: public_key` and `vapid: private_key`, or set `VAPID_PUBLIC_KEY` and `VAPID_PRIVATE_KEY`.

## Deployment

Merging to `main` deploys with Kamal once CI passes. See `.github/workflows/deploy.yml` and `config/deploy.yml`.

## Backups

Every night the app writes a checked copy of the database to `storage/backups` and keeps the last 14. They are on the same server as the app, so they protect against mistakes, not against losing the server.

Make one now:

```sh
bin/kamal app exec --reuse "bin/rails backup"
```

To restore one, stop the app, copy the chosen file over `storage/production.sqlite3`, delete `production.sqlite3-wal` and `production.sqlite3-shm` next to it, and start the app again.

## Error reports

Errors in production are saved and listed at `/error_reports` for admins, who also get a push alert for new ones. Make someone an admin with:

```sh
bin/kamal app exec --reuse "bin/rails admin:grant EMAIL=someone@example.com"
```

Each error keeps who hit it, the game, the page, the device and the last few steps. Browsers send theirs from `app/javascript/problems.js`, which also catches things that fail quietly, such as a move that never arrives. Text that players type is never sent, except what they write under "Something wrong?". New errors reach admins by push alert and email; when many come at once, the rest arrive as one grouped alert each hour.

An admin can make a read-only key on the errors screen. With it, `GET /error_reports.json` and `GET /error_reports/:id.json` answer to `Authorization: Bearer <key>`.
