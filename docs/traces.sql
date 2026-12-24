CREATE OR REPLACE VIEW traces AS
SELECT * REPLACE (CAST(time AS TIMESTAMPTZ) AS time)
FROM read_json(
  'tmp/traces/*.jsonl*',
  format = 'newline_delimited',
  columns = {
    time: 'VARCHAR', kind: 'VARCHAR', name: 'VARCHAR', id: 'VARCHAR', parent: 'VARCHAR',
    ms: 'DOUBLE', status: 'INTEGER', method: 'VARCHAR', path: 'VARCHAR', format: 'VARCHAR', prefetch: 'BOOLEAN',
    "user": 'BIGINT', game: 'BIGINT', device: 'VARCHAR', screen: 'VARCHAR', network: 'VARCHAR', release: 'VARCHAR', error: 'VARCHAR',
    sql_ms: 'DOUBLE', sql_count: 'INTEGER', view_ms: 'DOUBLE',
    attempt: 'INTEGER', wait_ms: 'DOUBLE',
    connect_ms: 'DOUBLE', download_ms: 'DOUBLE', ready_ms: 'DOUBLE', shown_ms: 'DOUBLE', bytes: 'BIGINT', tap: 'VARCHAR', tap_ms: 'DOUBLE',
    spans: 'STRUCT(name VARCHAR, detail VARCHAR, "at" DOUBLE, ms DOUBLE)[]', spans_dropped: 'INTEGER'
  }
);

CREATE OR REPLACE VIEW spans AS
SELECT id, time, kind, name AS inside, span.name, span.detail, span."at", span.ms
FROM (SELECT id, time, kind, name, unnest(spans) AS span FROM traces);

CREATE OR REPLACE VIEW trips AS
SELECT
  phone.time, phone."user", phone.game, phone.device, phone.release, phone.tap, phone.tap_ms, phone.path,
  phone.ms AS phone_ms, server.ms AS server_ms, phone.ms - server.ms AS network_ms, server.sql_ms, server.name, phone.id
FROM traces phone JOIN traces server ON server.id = phone.id AND server.kind = 'request'
WHERE phone.kind = 'browser' AND phone.name IN ('request', 'page');
