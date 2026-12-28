import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class FaceDatabase {
  static Database? _database;
  static const _dbName = 'anvieo_face.db';
  static const _dbVersion = 1;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE mst_face_templates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nik TEXT NOT NULL,
        face_embedding TEXT NOT NULL,
        liveness_score REAL NOT NULL DEFAULT 0.0,
        poses_captured INTEGER NOT NULL DEFAULT 0,
        poses_total INTEGER NOT NULL DEFAULT 7,
        capture_quality REAL NOT NULL DEFAULT 0.0,
        device_id TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
        synced_at TEXT,
        FOREIGN KEY (nik) REFERENCES hrm_employees_login_mobile(nik)
          ON DELETE CASCADE ON UPDATE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE log_face_capture (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nik TEXT NOT NULL,
        pose_index INTEGER NOT NULL,
        pose_type TEXT NOT NULL,
        confidence REAL NOT NULL DEFAULT 0.0,
        captured_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
        FOREIGN KEY (nik) REFERENCES hrm_employees_login_mobile(nik)
          ON DELETE CASCADE ON UPDATE CASCADE
      );
    ''');

    await db.execute('''
      CREATE INDEX idx_face_templates_nik
      ON mst_face_templates(nik);
    ''');

    await db.execute('''
      CREATE INDEX idx_face_capture_nik
      ON log_face_capture(nik);
    ''');
  }

  static Future<int> saveFaceTemplate({
    required String nik,
    required List<double> embedding,
    required double livenessScore,
    required int posesCaptured,
    required double captureQuality,
    String? deviceId,
    bool syncedFromServer = false,
  }) async {
    final db = await database;
    return db.insert('mst_face_templates', {
      'nik': nik,
      'face_embedding': jsonEncode(embedding),
      'liveness_score': livenessScore,
      'poses_captured': posesCaptured,
      'poses_total': 7,
      'capture_quality': captureQuality,
      'device_id': deviceId,
      'is_active': 1,
      if (syncedFromServer) 'synced_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> logCapture({
    required String nik,
    required int poseIndex,
    required String poseType,
    required double confidence,
  }) async {
    final db = await database;
    await db.insert('log_face_capture', {
      'nik': nik,
      'pose_index': poseIndex,
      'pose_type': poseType,
      'confidence': confidence,
    });
  }

  static Future<Map<String, dynamic>?> getFaceTemplate(String nik) async {
    final db = await database;
    final results = await db.query(
      'mst_face_templates',
      where: 'nik = ? AND is_active = 1',
      whereArgs: [nik],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  static Future<void> deactivateOldTemplates(String nik) async {
    final db = await database;
    await db.update(
      'mst_face_templates',
      {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()},
      where: 'nik = ?',
      whereArgs: [nik],
    );
  }

  static Future<void> clearAll() async {
    final db = await database;
    await db.delete('mst_face_templates');
    await db.delete('log_face_capture');
  }
}
