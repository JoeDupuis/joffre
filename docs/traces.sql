SET TimeZone = 'America/Vancouver';

CREATE OR REPLACE SECRET joffre_traces (
  TYPE r2,
  KEY_ID getenv('JOFFRE_TRACES_KEY_ID'),
  SECRET getenv('JOFFRE_TRACES_SECRET'),
  ACCOUNT_ID getenv('JOFFRE_TRACES_ACCOUNT_ID'),
  SCOPE 'r2://joffre-traces'
);

SET VARIABLE files = (
  SELECT list(file) FROM glob('r2://joffre-traces/raw/*/*.jsonl.gz')
  WHERE file >= 'r2://joffre-traces/raw/' || strftime(now()::TIMESTAMPTZ AT TIME ZONE 'UTC' - to_days(coalesce(try_cast(getenv('DAYS') AS INTEGER), 2)), '%Y-%m-%d')
);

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
    spans: 'STRUCT(name VARCHAR, detail VARCHAR, "at" DOUBLE, ms DOUBLE)[]', spans_dropped: 'INTEGER'
  }
);

CREATE OR REPLACE TEMP VIEW spans AS
SELECT id, time, kind, name AS inside, span.name, span.detail, span."at", span.ms
FROM (SELECT id, time, kind, name, unnest(spans) AS span FROM traces);

CREATE OR REPLACE TEMP VIEW trips AS
WITH redirects AS (
  SELECT turbo, "user", arg_min(name, time) AS name, arg_min(id, time) AS id, sum(ms) AS ms, sum(sql_ms) AS sql_ms
  FROM traces WHERE kind = 'request' AND turbo IS NOT NULL AND status IN (301, 302, 303, 307, 308)
  GROUP BY turbo, "user"
)
SELECT
  phone.time, phone."user", phone.game, phone.device, phone.release, phone.tap, phone.tap_ms, phone.path,
  coalesce(form.name, server.name) AS name,
  phone.ms AS phone_ms, server.ms + coalesce(form.ms, 0) AS server_ms, phone.ms - server.ms - coalesce(form.ms, 0) AS network_ms,
  server.sql_ms + coalesce(form.sql_ms, 0) AS sql_ms, server.id, form.id AS form_id
FROM traces phone
JOIN traces server ON server.kind = 'request' AND server.id = phone.id AND server."user" IS NOT DISTINCT FROM phone."user"
LEFT JOIN redirects form ON phone.redirect_ms IS NOT NULL AND form.turbo = server.turbo AND form."user" IS NOT DISTINCT FROM phone."user"
WHERE phone.kind = 'browser' AND phone.name IN ('request', 'page');
