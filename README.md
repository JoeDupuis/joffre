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

## Traces

In production every request, background job, live connection and browser timing leaves one line of JSON, so a slow tap can be followed from the phone to the database. Lines go to `storage/traces`, one file per 5 minutes. `ShipTracesJob` compresses finished files and moves them to the private R2 bucket `joffre-traces`, under `raw/<day>/`, where the bucket deletes them after 30 days. The app's bucket key comes from `TRACES_R2_ACCOUNT_ID`, `TRACES_R2_ACCESS_KEY_ID` and `TRACES_R2_SECRET_ACCESS_KEY`. Without them, files stay on the server for 30 days, or until they pass 500 MB.

What may be recorded is a fixed list, `Tracing::Trace::FIELDS`; anything else is dropped. Players and games are ids. Chat, typed text, emails, tokens, sign-in codes, invite codes and values inside queries are never kept. The table's "still here" pings, the minute by minute bot check, health checks and the trace uploads themselves are skipped. Only signed-in browsers can send timings. If tracing fails, the page carries on.

The app only writes to the bucket and never serves traces. To query them, install [DuckDB](https://duckdb.org) and use a separate read-only key for that bucket:

```sh
export JOFFRE_TRACES_ACCOUNT_ID=... JOFFRE_TRACES_KEY_ID=... JOFFRE_TRACES_SECRET=...
DAYS=7 duckdb -init docs/traces.sql
```

This loads the last days into three tables. Times are in milliseconds, and the newest lines arrive within about 10 minutes.

- `traces`: one row per thing that happened. `kind` is `request`, `job`, `cable` or `browser`
- `spans`: what happened inside each one (`sql`, `view`, `partial`, `http`, `enqueue`), with `at` counted from its start
- `trips`: each browser request next to its server request, with the tap before it and the time lost on the network

```sql
-- slowest moves by device
SELECT device, count(*), quantile_cont(phone_ms, 0.5), quantile_cont(phone_ms, 0.95)
FROM trips WHERE name = 'Games::PlaysController#create' GROUP BY device;

-- everything one player did around a time
SELECT * EXCLUDE spans FROM traces
WHERE "user" = 12 AND time BETWEEN '2026-12-24 20:40-08' AND '2026-12-24 20:45-08' ORDER BY time;

-- the timeline inside one request
SELECT * FROM spans WHERE id = '<id>' ORDER BY "at";
```

To record in development, start the app with `TRACES=1`.
