SET TimeZone = 'America/Vancouver';

CREATE OR REPLACE SECRET joffre_traces (
  TYPE r2,
  KEY_ID getenv('JOFFRE_TRACES_KEY_ID'),
  SECRET getenv('JOFFRE_TRACES_SECRET'),
  ACCOUNT_ID getenv('JOFFRE_TRACES_ACCOUNT_ID'),
  SCOPE 'r2://joffre-traces'
);

SET VARIABLE everything = (
  SELECT list(file) FROM glob('r2://joffre-traces/raw/*/*.jsonl.gz')
  WHERE file >= 'r2://joffre-traces/raw/' || strftime(now()::TIMESTAMPTZ AT TIME ZONE 'UTC' - to_days(coalesce(try_cast(getenv('DAYS') AS INTEGER), 2)), '%Y-%m-%d')
);
SET VARIABLE files = [file FOR file IN getvariable('everything') IF NOT regexp_matches(file, '-(logs|errors|hands)\.jsonl')];
SET VARIABLE log_files = [file FOR file IN getvariable('everything') IF contains(file, '-logs.jsonl')];
SET VARIABLE error_files = [file FOR file IN getvariable('everything') IF contains(file, '-errors.jsonl')] || getvariable('files')[1:1];
SET VARIABLE hand_files = [file FOR file IN getvariable('everything') IF contains(file, '-hands.jsonl')] || getvariable('files')[1:1];

CREATE OR REPLACE TEMP TABLE traces AS
FROM read_json(
  getvariable('files'),
  format = 'newline_delimited',
  ignore_errors = true,
  columns = {
    time: 'TIMESTAMPTZ', kind: 'VARCHAR', name: 'VARCHAR', id: 'VARCHAR', parent: 'VARCHAR', turbo: 'VARCHAR',
    ms: 'DOUBLE', status: 'INTEGER', method: 'VARCHAR', path: 'VARCHAR', format: 'VARCHAR', prefetch: 'BOOLEAN',
    "user": 'BIGINT', game: 'BIGINT', device: 'VARCHAR', screen: 'VARCHAR', network: 'VARCHAR', release: 'VARCHAR', error: 'VARCHAR',
    sql_ms: 'DOUBLE', sql_count: 'INTEGER', view_ms: 'DOUBLE', attempt: 'INTEGER', wait_ms: 'DOUBLE',
    connect_ms: 'DOUBLE', download_ms: 'DOUBLE', redirect_ms: 'DOUBLE', ready_ms: 'DOUBLE', shown_ms: 'DOUBLE', bytes: 'DOUBLE', tap: 'VARCHAR', tap_ms: 'DOUBLE',
    visit: 'VARCHAR', level: 'VARCHAR', detail: 'VARCHAR', message: 'VARCHAR', place: 'VARCHAR',
    ray: 'VARCHAR', line_ms: 'DOUBLE', front_ms: 'DOUBLE', body_ms: 'DOUBLE', player_line_ms: 'DOUBLE', edge_ms: 'DOUBLE', origin_ms: 'DOUBLE', city_ms: 'DOUBLE', server_ms: 'DOUBLE',
    spans: 'STRUCT(name VARCHAR, detail VARCHAR, "at" DOUBLE, ms DOUBLE)[]', spans_dropped: 'INTEGER'
  }
);

CREATE OR REPLACE TEMP TABLE errors AS
FROM read_json(
  getvariable('error_files'),
  format = 'newline_delimited',
  ignore_errors = true,
  columns = {
    time: 'TIMESTAMPTZ', release: 'VARCHAR', report: 'BIGINT', event: 'BIGINT', kind: 'VARCHAR', name: 'VARCHAR', message: 'VARCHAR',
    source: 'VARCHAR', occurrences: 'BIGINT', "user": 'BIGINT', game: 'BIGINT', page: 'VARCHAR', device: 'VARCHAR', user_agent: 'VARCHAR',
    screen: 'VARCHAR', screen_code: 'VARCHAR', "table": 'VARCHAR', move: 'INTEGER', id: 'VARCHAR', backtrace: 'VARCHAR[]', steps: 'STRUCT(ago INTEGER, "text" VARCHAR)[]'
  }
) WHERE event IS NOT NULL
QUALIFY row_number() OVER (PARTITION BY event ORDER BY len(steps) DESC NULLS LAST) = 1;

CREATE OR REPLACE TEMP TABLE logs AS
FROM read_json(
  getvariable('log_files'),
  format = 'newline_delimited',
  ignore_errors = true,
  columns = { time: 'TIMESTAMPTZ', release: 'VARCHAR', level: 'VARCHAR', id: 'VARCHAR', tags: 'VARCHAR[]', pid: 'INTEGER', "text": 'VARCHAR' }
);

CREATE OR REPLACE TEMP TABLE hands AS
FROM read_json(
  getvariable('hand_files'),
  format = 'newline_delimited',
  ignore_errors = true,
  columns = {
    time: 'TIMESTAMPTZ', "table": 'VARCHAR', hand: 'BIGINT', game: 'BIGINT', number: 'INTEGER', status: 'VARCHAR', dealer: 'INTEGER',
    scores: 'INTEGER[]', declarer: 'INTEGER', contract: 'INTEGER', points: 'INTEGER[]', rules: 'JSON', deal: 'VARCHAR[][]',
    moves: 'STRUCT(number INTEGER, seat INTEGER, kind VARCHAR, "value" VARCHAR, "user" BIGINT, actor VARCHAR, bot_version INTEGER, bot_level VARCHAR, bot_style VARCHAR, time TIMESTAMPTZ)[]'
  }
) WHERE hand IS NOT NULL
QUALIFY row_number() OVER (PARTITION BY hand ORDER BY time) = 1;

CREATE OR REPLACE TEMP VIEW spans AS
SELECT id, time, kind, name AS inside, span.name, span.detail, span."at", span.ms
FROM (SELECT id, time, kind, name, unnest(spans) AS span FROM traces);

CREATE OR REPLACE TEMP VIEW trips AS
WITH redirects AS (
  SELECT turbo, "user", arg_min(name, time) AS name, arg_min(id, time) AS id, sum(ms) AS ms, sum(sql_ms) AS sql_ms, sum(line_ms) AS line_ms, sum(front_ms) AS front_ms
  FROM traces WHERE kind = 'request' AND turbo IS NOT NULL AND status IN (301, 302, 303, 307, 308)
  GROUP BY turbo, "user"
), servers AS (
  SELECT * EXCLUDE spans FROM traces WHERE kind = 'request' AND id IS NOT NULL QUALIFY row_number() OVER (PARTITION BY id, "user" ORDER BY time) = 1
), phones AS (
  SELECT * EXCLUDE spans FROM traces WHERE kind = 'browser' AND name IN ('request', 'page') QUALIFY row_number() OVER (PARTITION BY id, "user" ORDER BY time) = 1
)
SELECT
  phone.time, phone."user", phone.game, phone.device, phone.release, phone.tap, phone.tap_ms, phone.path,
  coalesce(form.name, server.name) AS name,
  phone.ms AS phone_ms, server.ms + coalesce(form.ms, 0) AS server_ms, phone.ms - server.ms - coalesce(form.ms, 0) AS network_ms,
  server.sql_ms + coalesce(form.sql_ms, 0) AS sql_ms, server.id, form.id AS form_id,
  phone.wait_ms - phone.edge_ms - phone.origin_ms AS player_ms, phone.edge_ms AS cloudflare_ms,
  server.line_ms - phone.edge_ms AS line_ms, server.front_ms, server.ms AS rails_ms, phone.edge_ms + phone.origin_ms - server.line_ms - server.front_ms - server.ms AS back_ms,
  form.line_ms AS form_line_ms, form.front_ms AS form_front_ms, form.ms AS form_rails_ms, server.ray, server.body_ms, server.player_line_ms
FROM phones phone
JOIN servers server ON server.id = phone.id AND server."user" IS NOT DISTINCT FROM phone."user"
LEFT JOIN redirects form ON phone.redirect_ms IS NOT NULL AND form.turbo = server.turbo AND form."user" IS NOT DISTINCT FROM phone."user"
WHERE phone.id IS NOT NULL;
