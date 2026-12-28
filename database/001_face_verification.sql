-- =====================================================
-- ANVIEO ESS - Face Verification Tables
-- Relasi dengan hrm_employees_login_mobile (field: nik)
-- =====================================================

-- Tabel master template wajah (satu aktif per NIK)
CREATE TABLE IF NOT EXISTS mst_face_templates (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    nik             TEXT    NOT NULL,
    face_embedding  TEXT    NOT NULL,           -- JSON array of doubles
    liveness_score  REAL    NOT NULL DEFAULT 0.0,
    poses_captured  INTEGER NOT NULL DEFAULT 0,
    poses_total     INTEGER NOT NULL DEFAULT 7,
    capture_quality REAL    NOT NULL DEFAULT 0.0,
    device_id       TEXT,
    is_active       INTEGER NOT NULL DEFAULT 1,
    created_at      TEXT    NOT NULL DEFAULT (datetime('now','localtime')),
    updated_at      TEXT    NOT NULL DEFAULT (datetime('now','localtime')),
    synced_at       TEXT,

    FOREIGN KEY (nik) REFERENCES hrm_employees_login_mobile(nik)
        ON DELETE CASCADE ON UPDATE CASCADE
);

-- Index untuk performa query by NIK
CREATE INDEX IF NOT EXISTS idx_face_templates_nik
    ON mst_face_templates(nik);

CREATE INDEX IF NOT EXISTS idx_face_templates_active
    ON mst_face_templates(nik, is_active);

-- Tabel log setiap capture pose (untuk audit trail)
CREATE TABLE IF NOT EXISTS log_face_capture (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    nik          TEXT    NOT NULL,
    pose_index   INTEGER NOT NULL,
    pose_type    TEXT    NOT NULL,              -- center/left/right/up/down/blink/smile
    confidence   REAL    NOT NULL DEFAULT 0.0,
    captured_at  TEXT    NOT NULL DEFAULT (datetime('now','localtime')),

    FOREIGN KEY (nik) REFERENCES hrm_employees_login_mobile(nik)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_face_capture_nik
    ON log_face_capture(nik);

-- =====================================================
-- QUERY UTILITIES
-- =================================================----

-- Ambil template wajah aktif untuk NIK
-- SELECT * FROM mst_face_templates
-- WHERE nik = ? AND is_active = 1
-- ORDER BY created_at DESC LIMIT 1;

-- Ambil log capture untuk NIK pada hari ini
-- SELECT * FROM log_face_capture
-- WHERE nik = ? AND date(captured_at) = date('now','localtime')
-- ORDER BY captured_at ASC;

-- Nonaktifkan template lama sebelum insert baru
-- UPDATE mst_face_templates
-- SET is_active = 0, updated_at = datetime('now','localtime')
-- WHERE nik = ?;
