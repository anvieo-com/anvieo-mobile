import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class AttendanceDatabase {
  static Database? _db;

  static Future<Database> get _database async {
    _db ??= await _initDb();
    return _db!;
  }

  static Future<Database> _initDb() async {
    final dir = await getDatabasesPath();
    final dbPath = join(dir, 'attendance.db');
    return await openDatabase(
      dbPath,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS attendance_records (
            id TEXT PRIMARY KEY,
            employee_id TEXT NOT NULL,
            shift_id INTEGER,
            attendance_date TEXT NOT NULL,
            clock_in TEXT,
            clock_out TEXT,
            clock_in_address TEXT,
            clock_out_address TEXT,
            break_start TEXT,
            break_end TEXT,
            break_record TEXT,
            status TEXT DEFAULT 'pending',
            is_late INTEGER DEFAULT 0,
            late_minutes INTEGER DEFAULT 0,
            early_out INTEGER DEFAULT 0,
            early_out_minutes INTEGER DEFAULT 0,
            work_minutes INTEGER DEFAULT 0,
            is_day_off INTEGER DEFAULT 0,
            created_at TEXT,
            updated_at TEXT,
            payload TEXT,
            is_early INTEGER DEFAULT 0,
            is_clocked_in INTEGER DEFAULT 0,
            is_clocked_out INTEGER DEFAULT 0,
            snapshot_date TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS attendance_meta (
            key TEXT PRIMARY KEY,
            value TEXT
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // v2: kolom payload menyimpan snapshot JSON item API (shift bersarang)
        // agar kartu biru & Riwayat bisa membangun ulang data lengkap dari cache.
        // v3: kolom yang ditulis AttendanceService tetapi belum ada di tabel,
        // dan snapshot_date = tanggal baris itu tampil sebagai "hari ini".
        final info = await db.rawQuery('PRAGMA table_info(attendance_records)');
        final existing = info.map((c) => c['name']).toSet();
        const added = {
          'payload': 'TEXT',
          'is_early': 'INTEGER DEFAULT 0',
          'is_clocked_in': 'INTEGER DEFAULT 0',
          'is_clocked_out': 'INTEGER DEFAULT 0',
          'snapshot_date': 'TEXT',
        };
        for (final column in added.entries) {
          if (existing.contains(column.key)) continue;
          await db.execute('ALTER TABLE attendance_records ADD COLUMN ${column.key} ${column.value}');
        }
      },
    );
  }

  @visibleForTesting
  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static String _todayStr() {
    final today = DateTime.now();
    return '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
  }

  static Future<void> clearAll() async {
    final db = await _database;
    await db.delete('attendance_records');
    await db.delete('attendance_meta');
  }

  static Future<List<Map<String, dynamic>>> getTodayAllShifts() async {
    final db = await _database;
    return await db.query(
      'attendance_records',
      where: 'snapshot_date = ?',
      whereArgs: [_todayStr()],
      orderBy: 'clock_in DESC',
    );
  }

  static Future<String?> getMeta(String key) async {
    final db = await _database;
    final row = await db.query('attendance_meta', where: 'key = ?', whereArgs: [key], limit: 1);
    if (row.isEmpty) return null;
    return row.first['value'] as String?;
  }

  static Future<void> setMeta(String key, String value) async {
    final db = await _database;
    await db.insert('attendance_meta', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Konversi baris SQLite menjadi record siap pakai. Jika baris menyimpan
  /// snapshot API di kolom `payload`, decode dan merge agar struktur sama
  /// dengan respons API (termasuk objek `shift` bersarang).
  static Map<String, dynamic> dbRowToRecord(Map<String, dynamic> row) {
    final map = Map<String, dynamic>.from(row);
    final payload = map['payload'];
    if (payload is String && payload.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map) {
          map.addAll(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }
    return map;
  }

  static Future<Map<String, List<Map<String, dynamic>>>> getAttendanceMapByMonth(int year, int month) async {
    final db = await _database;
    final prefix = '$year-${month.toString().padLeft(2, '0')}';
    final rows = await db.query(
      'attendance_records',
      where: 'attendance_date LIKE ?',
      whereArgs: ['$prefix%'],
      orderBy: 'attendance_date DESC',
    );
    final Map<String, List<Map<String, dynamic>>> map = {};
    for (final row in rows) {
      final rawDate = row['attendance_date'] as String? ?? '';
      final cleanDate = rawDate.split('T').first.split(' ').first.trim();
      if (cleanDate.isEmpty) continue;
      // Merge payload snapshot API agar objek `shift` bersarang & field lain
      // tersedia untuk kartu riwayat (struktur sama dengan respons API).
      map.putIfAbsent(cleanDate, () => []).add(dbRowToRecord(row));
    }
    return map;
  }

  static Future<void> saveTodayAttendance(List<Map<String, dynamic>> records, bool isDayOff, {String? message}) async {
    final db = await _database;
    final dateStr = _todayStr();
    final batch = db.batch();
    // Shift malam kemarin ikut tampil hari ini, jadi tanggal absensinya tetap
    // tanggal masuk; penanda "tampil hari ini" ada di snapshot_date.
    batch.update('attendance_records', {'snapshot_date': null}, where: 'snapshot_date IS NOT NULL');
    batch.delete('attendance_records', where: 'attendance_date LIKE ?', whereArgs: ['$dateStr%']);
    for (final record in records) {
      final data = Map<String, dynamic>.from(record);
      if ((data['attendance_date'] ?? '').toString().isEmpty) data['attendance_date'] = dateStr;
      data['snapshot_date'] = dateStr;
      batch.insert('attendance_records', data, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    batch.insert('attendance_meta', {'key': 'is_day_off', 'value': isDayOff ? 'true' : 'false'}, conflictAlgorithm: ConflictAlgorithm.replace);
    if (message != null) {
      batch.insert('attendance_meta', {'key': 'message', 'value': message}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// Simpan riwayat absensi dari API untuk halaman Riwayat. Isi rentang
  /// [startDate]..[endDate] (yyyy-MM-dd) diganti seluruhnya, supaya jadwal
  /// `sched-*` yang basi dan absensi yang dihapus di server tidak tertinggal.
  /// Snapshot hari ini tidak ditimpa: isinya lebih lengkap (zona waktu, jam
  /// istirahat) dan dipakai kartu hari ini serta cadangan offline beranda.
  static Future<void> saveHistoryAttendance(
    List<Map<String, dynamic>> records, {
    required String startDate,
    required String endDate,
  }) async {
    final db = await _database;
    final today = _todayStr();
    await db.transaction((txn) async {
      final todayRows = await txn.query(
        'attendance_records',
        columns: ['id'],
        where: 'snapshot_date = ?',
        whereArgs: [today],
      );
      final todayIds = todayRows.map((r) => r['id']).toSet();
      final batch = txn.batch();
      batch.delete(
        'attendance_records',
        where: 'substr(attendance_date, 1, 10) BETWEEN ? AND ? AND (snapshot_date IS NULL OR snapshot_date <> ?)',
        whereArgs: [startDate, endDate, today],
      );
      for (final record in records) {
        final row = Map<String, dynamic>.from(record);
        final rawDate = row['attendance_date']?.toString() ?? '';
        final cleanDate = rawDate.split('T').first.split(' ').first.trim();
        if (cleanDate.isEmpty || todayIds.contains(row['id'])) continue;
        row['attendance_date'] = cleanDate;
        batch.insert('attendance_records', row, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }
}
