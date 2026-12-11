-- Mihrab backend schema (Cloudflare D1 / SQLite).

-- Admin users. Identity comes from Cloudflare Access; this table assigns roles.
CREATE TABLE admin_users (
  email        TEXT PRIMARY KEY,
  display_name TEXT NOT NULL DEFAULT '',
  role         TEXT NOT NULL CHECK (role IN ('owner','editor','reviewer','viewer')),
  disabled     INTEGER NOT NULL DEFAULT 0,
  created_at   TEXT NOT NULL,
  created_by   TEXT NOT NULL
);

-- Downloadable content: adhkar.json, quran.sqlite, sounds, etc.
CREATE TABLE content_items (
  id         TEXT PRIMARY KEY,
  key        TEXT NOT NULL UNIQUE,
  kind       TEXT NOT NULL CHECK (kind IN ('json','database','sound')),
  title      TEXT NOT NULL,
  license    TEXT NOT NULL DEFAULT '',
  source_url TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL,
  created_by TEXT NOT NULL
);

-- Every uploaded version goes through draft -> in_review -> approved -> published.
CREATE TABLE content_versions (
  id            TEXT PRIMARY KEY,
  item_id       TEXT NOT NULL REFERENCES content_items(id),
  version       INTEGER NOT NULL,
  status        TEXT NOT NULL CHECK (status IN ('draft','in_review','approved','rejected','published','archived')),
  r2_key        TEXT NOT NULL,
  sha256        TEXT NOT NULL,
  bytes         INTEGER NOT NULL,
  notes         TEXT NOT NULL DEFAULT '',
  created_by    TEXT NOT NULL,
  created_at    TEXT NOT NULL,
  submitted_by  TEXT, submitted_at TEXT,
  reviewed_by   TEXT, reviewed_at  TEXT, review_note TEXT,
  published_by  TEXT, published_at TEXT,
  UNIQUE (item_id, version)
);
CREATE INDEX content_versions_status ON content_versions(status);

-- Signed manifests, newest wins.
CREATE TABLE manifests (
  version    INTEGER PRIMARY KEY,
  payload    TEXT NOT NULL,
  signature  TEXT NOT NULL,
  key_id     TEXT NOT NULL,
  created_by TEXT NOT NULL,
  created_at TEXT NOT NULL
);

-- Remote configuration.
CREATE TABLE flags (
  key             TEXT PRIMARY KEY,
  enabled         INTEGER NOT NULL DEFAULT 0,
  rollout_percent INTEGER NOT NULL DEFAULT 100 CHECK (rollout_percent BETWEEN 0 AND 100),
  min_app_version TEXT,
  description     TEXT NOT NULL DEFAULT '',
  updated_by      TEXT NOT NULL,
  updated_at      TEXT NOT NULL
);
CREATE TABLE config_values (
  key        TEXT PRIMARY KEY,
  value      TEXT NOT NULL,
  updated_by TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
CREATE TABLE config_meta (
  id                    INTEGER PRIMARY KEY CHECK (id = 1),
  config_version        INTEGER NOT NULL,
  min_supported_version TEXT
);
INSERT INTO config_meta (id, config_version, min_supported_version) VALUES (1, 1, NULL);

-- Announcements shown in the app.
CREATE TABLE announcements (
  id           TEXT PRIMARY KEY,
  title_ar     TEXT NOT NULL,
  title_en     TEXT NOT NULL,
  body_ar      TEXT NOT NULL,
  body_en      TEXT NOT NULL,
  status       TEXT NOT NULL CHECK (status IN ('draft','published','archived')),
  published_at TEXT,
  expires_at   TEXT,
  created_by   TEXT NOT NULL,
  created_at   TEXT NOT NULL,
  updated_at   TEXT NOT NULL
);

-- Audit log of every admin change.
CREATE TABLE audit_log (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  at          TEXT NOT NULL,
  actor       TEXT NOT NULL,
  role        TEXT NOT NULL,
  action      TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id   TEXT NOT NULL,
  detail      TEXT NOT NULL DEFAULT '{}'
);
CREATE INDEX audit_log_at ON audit_log(at);

-- Opt-in crash and hang reports (no personal data; kept 90 days).
CREATE TABLE diagnostics (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  received_at TEXT NOT NULL,
  app_version TEXT NOT NULL,
  os          TEXT NOT NULL,
  kind        TEXT NOT NULL,
  report      TEXT NOT NULL
);

-- Privacy-preserving usage counters: daily totals only, no identifiers.
CREATE TABLE usage_daily (
  day    TEXT NOT NULL,
  metric TEXT NOT NULL,
  count  INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (day, metric)
);

CREATE TABLE rate_limits (
  bucket       TEXT NOT NULL,
  window_start INTEGER NOT NULL,
  count        INTEGER NOT NULL,
  PRIMARY KEY (bucket, window_start)
);

-- Anonymous assistant tokens (stored hashed), used only for rate limiting.
CREATE TABLE assistant_tokens (
  token_hash   TEXT PRIMARY KEY,
  created_at   TEXT NOT NULL,
  last_used_at TEXT,
  disabled     INTEGER NOT NULL DEFAULT 0
);

-- Reference texts for verifying assistant citations, loaded from the app's
-- content database with tools/seed_reference.py. Never written by the model.
CREATE TABLE ref_ayah (
  surah           INTEGER NOT NULL,
  ayah            INTEGER NOT NULL,
  text            TEXT NOT NULL,
  text_normalized TEXT NOT NULL,
  PRIMARY KEY (surah, ayah)
);
CREATE VIRTUAL TABLE ref_ayah_fts USING fts5(text_normalized, content='ref_ayah');
CREATE TABLE ref_hadith (
  id          INTEGER NOT NULL,
  language    TEXT NOT NULL,
  title       TEXT NOT NULL,
  text        TEXT NOT NULL,
  text_normalized TEXT NOT NULL,
  grade       TEXT NOT NULL,
  attribution TEXT NOT NULL,
  PRIMARY KEY (id, language)
);
