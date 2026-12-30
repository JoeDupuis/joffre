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
- `app/models/bot.rb` and `app/models/bot`: the bots. A bot sees only what a player in its seat would see, imagines many ways the hidden cards could be dealt, plays each one out and picks what does best on average. See [The bots](#the-bots)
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

## Deleting an account

Players delete their own account at `/account/deletion/new`, which also opens signed out for the app stores. `AccountDeletion` removes the `users` row and everything tied to it. A bot takes the seat in games with other people, and games with nobody else are deleted. A new table that points at `users` must say what happens to its rows; a test checks it.

`/privacy` and `/terms` are in `app/views/pages`, one file per language. Update them, and their date, when the app records something new, keeps it longer or uses another service. The contact address they show is `config.x.contact_email` in `config/application.rb`; without one, they point to the feedback form.

## Backups

Every night the app writes a checked copy of the database to `storage/backups` and keeps the last 14. They are on the same server as the app, so they protect against mistakes, not against losing the server.

Make one now:

```sh
bin/kamal app exec --reuse "bin/rails backup"
```

To restore one, stop the app, copy the chosen file over `storage/production.sqlite3`, delete `production.sqlite3-wal` and `production.sqlite3-shm` next to it, and start the app again.

## Recorded hands

Every hand is kept in `played_hands`, with its deal, dealer, rules, scores before the hand, contract and points, and every bid and card in `played_moves`. They are there to tune the bots and, later, to match players with bots of their level. Seats go from 0 to 3 in playing order, so seats 0 and 2 are partners, and `scores` and `points` list their team first. A card is a number from 0 to 31: its colour (blue, green, brown, red) times 8, plus its rank. A bid without a value is a pass. `actor` tells a person from a bot or a bot standing in for someone who is away; leave stand-ins out when looking at how a person plays. Deleting an account leaves the hands but removes the player from them.

The small code near the top of the table, such as `Screen: HZRRRB`, says where a screenshot comes from. `ScreenCode.read("HZRRRB")` turns it into `312-3-21`: the game's id, the hand's number (it starts again at 0 after 63), and how many bids and cards were made in that hand. Screenshots from December 25, 2026 show `312-3-21` itself. The last bid or card made is the played move with that number:

```ruby
Game.find(312).played_hands.where(number: 3).last.moves.find_by(number: 21)
```

When everyone passes and the cards are dealt again, the hand keeps its number, so look at the cards to tell which `played_hands` row it was.

## The bots

- `Bot::Belief` favours the hidden hands that fit what others bid and the trump they named.
- `Bot::Habits` is how the bots imagine the rest of a hand: quick choices learned from what they worked out slowly in their own games, kept in `config/bots/habits.json`. `Bot::Instinct` is the simpler, hand-written version.
- `Bot::Experience` is what a bot learned by playing about 29 million hands against itself: a small neural network, kept in `config/bots/experience.bin`, that says how good each bid or card is for what the player can see. It answers in about a millisecond. It only knows the usual rules (`Bot::View#usual_rules?`); with others, bots rely on imagining hands alone.
- `Bot::Level` is how a bot thinks. `easy`, `medium`, `strong` and `best` imagine more and more hands, `veteran` goes by experience alone, and `expert` bids by experience and adds both to choose a card. `loner` bids by experience but chooses cards by imagining hands, without believing what others bid. `simple` counts the cards in its hand to bid, plays by habit and ignores the score. `config.x.bot_level` gives every bot the same level; tests set it to `easy` to stay fast, and without it each bot has its own.
- `Bot::Style` is how a bot likes to play: how eager it is to bid, how far it raises, if it likes to jump, what it likes to open with, and which level it thinks at. `Bot::STYLES` gives each bot its own, so they differ in skill on purpose. Fernande, who goes all in, only sits in private games made by a player with the `all_in_bot` switch, and then takes the first bot seat. Fernande bids 12 when at least 25 of 100 imagined hands would make it (`all_or_nothing`). Below that chance, no bot jumps to 10 or more just out of boldness. Rosaire, who now and then plays the second-best card (`slips`), only sits in private games where every player has the `odd_bot` switch, and leaves the seat to a regular bot when a player without it joins (`Bot.send_odd_away`). `memory` is how many tricks a bot remembers. Everyone remembers the zeros and trumps, but a bot with a short memory forgets the other cards of older tricks, and who had run out of a colour.
- Before playing a zero with another card in hand, a bot pictures 100 ways the hidden cards could be dealt. The red zero needs its own team to take the trick at least half the time, and the brown one the other team. The red zero is never led unless nothing left can beat it. This costs the stronger bots about a quarter of a point a hand, but they no longer give points away in a way that looks careless.
- `Bot::Banter` is what bots say in the table chat, a few lines a game. They only speak in private games, only players with the `bot_banter` switch see them, and they never count as unread messages. Playing it safe is only called once a hand is over and every card has been seen, to an opponent: a bid of 6 or 7 that made 8 or more, or a pass with at least five of the 6s and 7s. Rosaire's hiccups come at random, at most twice a game, so they say nothing about the cards; only players with the `odd_bot` switch see them. Between cards about as good, bots throw the lower one.

To see if a change makes bots better, play two of them against each other. Each deal is played twice with the seats swapped, so luck cancels out:

```sh
bin/rails bots:compare A=expert-gambler B=strong DEALS=400
```

`own` stands for the style's own level, as in `A=own-sitter`.

`bin/rails bots:teach HANDS=2000` plays the bots against each other and updates their habits.

To learn from the recorded hands, now and then:

```sh
bin/kamal app exec --reuse "bin/rails bots:study"
```

It says which `Bot::Belief` numbers would match best how people really bid and pick trump, and how many points each player gives up per card compared to the strong bot, which is a measure of their level. Change the numbers by hand, check with `bots:compare`, then raise `Bot::VERSION`.

## Error reports

Errors in production are saved and listed at `/error_reports` for admins. Make someone an admin with:

```sh
bin/kamal app exec --reuse "bin/rails admin:grant EMAIL=someone@example.com"
```

Each error keeps who hit it, the game, the page, the device and the last few steps. Browsers send theirs from `app/javascript/problems.js`, which also catches things that fail quietly, such as a move that never arrives. Text that players type is never sent, except what they write under "Feedback". Admins get a push alert only for a serious error, one that hit 3 players or happened 10 times within an hour (at most once a day for the same error, and 3 alerts an hour in all), or an email if no device could be reached. Under "Feedback", a message about something broken always reaches them by push alert and email; an idea is a push alert only, or an email if no device could be reached. Everything else waits for the daily check of the error files below.

An admin can make a read-only key on the errors screen. With it, `GET /error_reports.json` and `GET /error_reports/:id.json` answer to `Authorization: Bearer <key>`.

## Traces

In production every request, background job, live connection and browser event leaves one line of JSON, so a tap can be followed from the phone to the database. Browsers send timings, taps, console messages, errors (also the ones too small to report), messages shown on screen and quiet endings such as a cancelled passkey or a refused microphone, before sign-in too. Lines go to `storage/traces`, one file per 5 minutes. `ShipTracesJob` compresses finished files and moves them to the private R2 bucket `joffre-traces`, under `raw/<day>/`, where the bucket deletes them after 30 days. The app's bucket key comes from `TRACES_R2_ACCOUNT_ID`, `TRACES_R2_ACCESS_KEY_ID` and `TRACES_R2_SECRET_ACCESS_KEY`. Without them, files stay on the server for 30 days, or until they pass 500 MB.

What may be recorded is a fixed list, `Tracing::Trace::FIELDS`; anything else is dropped. Players and games are ids. Chat, typed text, emails, tokens, sign-in codes, invite codes and values inside queries are never kept. The table's "still here" pings, the minute by minute bot check, health checks and the trace uploads themselves are skipped. Console and error text is shortened and cleaned: emails, addresses, codes and quoted words are hidden, and objects are named by their type. A message shown on screen is saved as its translation key. A visit without a player is kept in the browser, and sent only once something fails, a form is sent, a passkey is tried or the person signs in; known bots are left out. Those rows have tighter limits and their own files (`-visitors`), so they can't crowd out players. A random `visit` number, kept until the tab closes, ties together what one tab did before and after sign-in. If tracing fails, the page carries on.

Three more kinds of files go to the same bucket the same way, with the same 30 days, so a problem can be looked into without opening a connection to the server:

- `HHMM-errors.jsonl.gz`: every error report from the server and from browsers, with its message, backtrace, page, device, last steps, and the player and game as ids. The words of a "Feedback" message are left out; an admin reads those in the app. When the browser adds its steps to a server error, the same `event` is written a second time
- `HHMM-logs.jsonl.gz`: a copy of what Rails logs. Submitted values, quoted text, emails, codes, tokens, network addresses and unusual parts of page addresses are hidden; record ids, bids and teams stay. `id` is the request or job id, the same as in the traces
- `HHMM-hands.jsonl.gz`: every hand that is over, with the deal, the bids and the cards as in "Recorded hands". `table` is the start of what `ScreenCode.read` says for the code on a screenshot, such as `312-3`, and the last part is the `number` of the move. Cards read `red-0`, players are ids

The container's own output is unchanged and still goes to journald, unshortened. What Rails doesn't log itself (Thruster, Puma's start-up, a container that can't boot, the photo sidecar) is only there, and so are the last minutes if the app dies and doesn't come back.

`ShipTracesJob` also keeps one row of counts per day in `daily_totals` (sign-ups, players, players per city, hands, devices, errors) and copies them all to `totals/daily.json` in the same bucket, outside `raw/`, so they are never deleted. A finished day is not counted again, except for what its new players do in their first week. Counts never go down when a game, an account or an error is deleted later. `errors` stops at about 50 per problem, because only the newest events are kept. Each day has the counts for everyone and without the admins. `places_in_week` counts the people who played in the last 7 days by the city and region Cloudflare guessed at their latest visit (`VisitPlace`, saved on `users` at most once an hour, never with the network address). It needs the managed transform "Add visitor location headers" on the Cloudflare zone; without it nothing is saved. People with no known city are left out of it. A usage dashboard outside the app reads that file.

`ReadServerJob` reads the server's CPU, memory and drive from `/proc` every minute into `server_readings`, kept 30 days. Inside the container `/proc` shows the whole server. `drive_wait_ms` is the average time for one write, and `drive_stuck_ms` is how long something waited on the drive, per minute. `ShipTracesJob` copies them as 15-minute averages and worst minutes to `totals/server.json`.

The app only writes to the bucket and never serves what is in it. To query them, install [DuckDB](https://duckdb.org) and use a separate read-only key for that bucket:

```sh
export JOFFRE_TRACES_ACCOUNT_ID=... JOFFRE_TRACES_KEY_ID=... JOFFRE_TRACES_SECRET=...
DAYS=7 duckdb -init docs/traces.sql
```

This loads the last days into these tables. Times are in milliseconds, and the newest lines arrive within about 10 minutes.

- `traces`: one row per thing that happened. `kind` is `request`, `job`, `cable`, `browser` or `line`
- `spans`: what happened inside each one (`sql`, `view`, `partial`, `http`, `enqueue`), with `at` counted from its start
- `errors`: one row per time an error happened
- `logs`: one row per message in the server log
- `hands`: one row per hand that is over, with its `moves`
- `trips`: each browser request next to its server request, with the tap before it, the time lost on the network, and where a wait happened (see below)

```sql
-- slowest moves by device
SELECT device, count(*), quantile_cont(phone_ms, 0.5), quantile_cont(phone_ms, 0.95)
FROM trips WHERE name = 'Games::PlaysController#create' GROUP BY device;

-- everything one player did around a time
SELECT * EXCLUDE spans FROM traces
WHERE "user" = 12 AND time BETWEEN '2026-12-24 20:40-08' AND '2026-12-24 20:45-08' ORDER BY time;

-- one visit from start to end, sign-in included
SELECT time, name, error, detail, message, tap, path, ms FROM traces WHERE visit = '<visit>' ORDER BY time;

-- quiet endings and errors in browsers
SELECT name, error, detail, message, device, count(*) FROM traces
WHERE kind = 'browser' AND (error IS NOT NULL OR message IS NOT NULL OR level IN ('warn', 'error')) GROUP BY ALL ORDER BY count(*) DESC;

-- the server log of one request
SELECT time, level, text FROM logs WHERE id = '<id>' ORDER BY time;

-- the hand behind a screenshot whose code reads 312-3-21
-- (two hands show up when everyone passed and the cards were dealt again)
SELECT hand, status, move.* FROM (SELECT hand, status, unnest(moves) AS move FROM hands WHERE "table" = '312-3') ORDER BY hand, move.number;

-- the timeline inside one request
SELECT * FROM spans WHERE id = '<id>' ORDER BY "at";
```

### Where a request waited

Two Cloudflare rules on the joffre.ca zone (Rules, Transform Rules) mark each request except `/cable`:

- `joffre_edge_stamp` (request headers) sets `X-Edge-Stamp` to when Cloudflare received the request, in seconds and milliseconds, then the player's round trip to Cloudflare over TCP and over QUIC. It also removes any `X-Request-Start` the client sent, so the first one to set it is kamal-proxy, when the request reaches the server. A client can't fake either header on joffre.ca
- `joffre_edge_timing` (response headers) adds `edge` and `origin` to `Server-Timing`, which the browser sends back with its own timings

In order, a request's time is split into these columns of `trips`:

- `player_ms`: the player's connection to Cloudflare, there and back
- `cloudflare_ms`: inside Cloudflare
- `line_ms`: from Cloudflare to the server's proxy, so the tunnel and the home line. In `traces`, `line_ms` starts when Cloudflare received the request, so it also holds Cloudflare's own time; `trips` takes `cloudflare_ms` out of it. `form_line_ms` still holds it
- `front_ms`: from the proxy to Rails, so the proxy, Thruster and Puma's queue. `body_ms` is the part Puma spent waiting for the rest of a form
- `rails_ms`: Rails
- `back_ms`: from Rails back to Cloudflare

After a form, these are for the page it led to; the form itself is in `form_line_ms`, `form_front_ms` and `form_rails_ms`. `ray` is Cloudflare's number for the request, without the city, so no place is kept. `line_ms` compares two clocks: when nothing is slow, `line_ms` and `back_ms` are close to each other, and half of their difference is how far apart the clocks are.

The server also opens a connection to Cloudflare every 5 seconds, outside the tunnel. Each try is a `line` row in `traces` named `cloudflare`, with an `error` if there was no answer in 4 seconds, and `line_readings` keeps one summary per minute for 30 days. `totals/server.json` has them every 15 minutes, under `line`.

```sql
-- where the slow requests waited
SELECT time, name, phone_ms, player_ms, cloudflare_ms, line_ms, front_ms, rails_ms, back_ms, form_line_ms, form_front_ms
FROM trips WHERE phone_ms > 2000 ORDER BY time;

-- the line to Cloudflare, by minute
SELECT date_trunc('minute', time) AS minute, median(ms), max(ms), count(error) FROM traces WHERE kind = 'line' AND name = 'cloudflare' GROUP BY minute ORDER BY minute;
```

`ShipTracesJob` also adds these steps up for the flame charts of the server dashboard, before each file leaves the server. `Trip` holds the server's part of each request for 2 days, until the browser's part arrives, and `TripDay` keeps one row per Vancouver day forever, copied to `totals/trips.json` for the last 30 days. A day is a list of buckets by total time, each 5% wider than the one before, with the number of requests and the sum of each step. Buckets of several days can be added together, so any percentile of any period can be read from them: skip requests from the fastest bucket up, then average the steps of those around the percentile. Prefetches and what nobody waits for (`Trip::NOT_WAITED_FOR`, such as telling the server which move was seen) are left out. `page` is the time spent in views, without their queries, and `rest` is the rest of Rails.

#### Finding which part of the way is slow

Every 5 seconds, small checks time separate parts of the way, so a lag can be placed by which of them slow down together:

- `path check` rows, from the browser of each player with a table open and in front: `city_ms` is an answer from the Cloudflare city the player enters by, without going further. `server_ms` is `/up`, all the way to Rails and back. A check that failed keeps its time and has an `error` that says which part and why: `TimeoutError` after 15 seconds, `Unfinished` when the player left or reloaded before the answer, or a status such as `Status502` during a deploy
- `line` rows named `round trip`, from the server: `/up` by its public address, so out to the Cloudflare city nearest the server (`detail`) and back through the tunnel
- `line` rows named `tunnel`, from the server: a connection to one of the addresses the tunnel can use (`place`), each in turn. It is TCP, while the tunnel itself uses QUIC

If `city_ms` is slow, it is the player's connection, or Cloudflare in that city when many players have it at once. If only `server_ms` is slow while `round trip` is fast, it is between the player's city and the tunnel. If `round trip` is slow too, it is the tunnel, the home line or the server, and the other `line` rows tell which.

```sql
SELECT time_bucket(INTERVAL 1 minute, time) AS minute,
  median(city_ms) AS city, max(city_ms) AS city_worst, median(server_ms) AS server, max(server_ms) AS server_worst,
  median(ms) FILTER (name = 'round trip') AS round_trip, max(ms) FILTER (name = 'round trip') AS round_trip_worst,
  max(ms) FILTER (name = 'tunnel') AS tunnel_worst, count(error) FILTER (kind = 'line') AS line_failures,
  count(DISTINCT "user") FILTER (city_ms > 1000) AS slow_to_city, count(DISTINCT "user") FILTER (server_ms > 1000) AS slow_to_server,
  count(error) FILTER (name = 'path check') AS path_failures
FROM traces WHERE kind = 'line' OR name = 'path check' GROUP BY minute ORDER BY minute;
```

To record something new in the browser, call `window.problems?.happened("name", { error, detail, ms })` and add the name to `BrowserTrace::EVENTS`.

To record in development, start the app with `TRACES=1`.
