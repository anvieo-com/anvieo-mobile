import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class UserDatabase {
  static Database? _database;
  static const _dbName = 'anvieo_user.db';
  static const _dbVersion = 5;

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
      onUpgrade: _onUpgrade,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE mst_user (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        employee_id TEXT NOT NULL,
        emp_number TEXT NOT NULL,
        name TEXT NOT NULL,
        username TEXT NOT NULL,
        tenant_schema TEXT NOT NULL,
        is_activated INTEGER NOT NULL DEFAULT 0,
        is_registered INTEGER NOT NULL DEFAULT 0,
        face_registered INTEGER NOT NULL DEFAULT 0,
        device_bound INTEGER NOT NULL DEFAULT 0,
        unit_bisnis TEXT,
        cabang TEXT,
        wilayah TEXT,
        gudang TEXT,
        avatar TEXT,
        role TEXT,
        active_branch_id TEXT,
        branches TEXT,
        features TEXT,
        login_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
      );
    ''');
  }

  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // v4: pastikan kolom avatar & wilayah ada. db.execute ALTER akan
    // gagal (tertelan) bila kolom sudah ada, jadi aman dijalankan ulang.
    // Ini menutup DB yang dibuat di versi 3 tanpa kolom wilayah —
    // _onCreate versi 3 lama TIDAK membuat kolom wilayah padahal
    // saveLoginData meng-insert-nya.
    if (oldVersion < 4) {
      try {
        await db.execute("ALTER TABLE mst_user ADD COLUMN avatar TEXT");
      } catch (_) {}
      try {
        await db.execute("ALTER TABLE mst_user ADD COLUMN wilayah TEXT");
      } catch (_) {}
    }
    // v5: role, wilayah aktif, daftar wilayah, dan fitur role (JSON). Isinya menyusul
    // dari /auth/me saat aplikasi dibuka dengan jaringan.
    if (oldVersion < 5) {
      for (final column in ['role', 'active_branch_id', 'branches', 'features']) {
        await db.execute('ALTER TABLE mst_user ADD COLUMN $column TEXT');
      }
    }
  }

  static Future<void> saveLoginData(Map<String, dynamic> data) async {
    final db = await database;
    String? avatar;
    if (data['avatar'] != null && data['avatar'].toString().isNotEmpty) {
      avatar = data['avatar'].toString();
    } else {
      final existing = await db.query('mst_user', limit: 1);
      avatar = existing.isNotEmpty ? existing.first['avatar'] as String? : null;
    }
    final row = {
      'user_id': data['user_id'] ?? 0,
      'employee_id': data['employee_id'] ?? '',
      'emp_number': data['emp_number'] ?? '',
      'name': data['name'] ?? '',
      'username': data['username'] ?? '',
      'tenant_schema': data['tenant_schema'] ?? '',
      'is_activated': (data['is_activated'] ?? false) ? 1 : 0,
      'is_registered': (data['is_registered'] ?? false) ? 1 : 0,
      'face_registered': (data['face_registered'] ?? false) ? 1 : 0,
      'device_bound': (data['device_bound'] ?? false) ? 1 : 0,
      'unit_bisnis': data['unit_bisnis'] != null ? jsonEncode(data['unit_bisnis']) : null,
      'cabang': data['cabang'] != null ? jsonEncode(data['cabang']) : null,
      'wilayah': data['wilayah'] != null ? jsonEncode(data['wilayah']) : null,
      'gudang': data['gudang'] != null ? jsonEncode(data['gudang']) : null,
      'avatar': avatar,
      ..._branchAccessRow(data),
    };
    await db.transaction((txn) async {
      await txn.delete('mst_user');
      await txn.insert('mst_user', row);
    });
  }

  static Map<String, dynamic> _branchAccessRow(Map<String, dynamic> data) => {
        'role': data['role'] != null ? jsonEncode(data['role']) : null,
        'active_branch_id': data['active_branch_id']?.toString(),
        'branches': data['branches'] != null ? jsonEncode(data['branches']) : null,
        'features': data['features'] != null ? jsonEncode(data['features']) : null,
      };

  /// Simpan role, wilayah aktif, daftar wilayah, dan fitur dari server.
  static Future<void> saveBranchAccess(Map<String, dynamic> data) async {
    final db = await database;
    await db.update('mst_user', {
      ..._branchAccessRow(data),
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<Map<String, dynamic>?> getUser() async {
    final db = await database;
    final results = await db.query('mst_user', limit: 1);
    if (results.isEmpty) return null;

    final row = results.first;
    return {
      'user_id': row['user_id'],
      'employee_id': row['employee_id'],
      'emp_number': row['emp_number'],
      'name': row['name'],
      'username': row['username'],
      'tenant_schema': row['tenant_schema'],
      'is_activated': row['is_activated'] == 1,
      'is_registered': row['is_registered'] == 1,
      'face_registered': row['face_registered'] == 1,
      'device_bound': row['device_bound'] == 1,
      'avatar': row['avatar'],
      'unit_bisnis': row['unit_bisnis'] != null ? jsonDecode(row['unit_bisnis'] as String) : null,
      'cabang': row['cabang'] != null ? jsonDecode(row['cabang'] as String) : null,
      'wilayah': row['wilayah'] != null ? jsonDecode(row['wilayah'] as String) : null,
      'gudang': row['gudang'] != null ? jsonDecode(row['gudang'] as String) : null,
      'role': row['role'] != null ? jsonDecode(row['role'] as String) : null,
      'active_branch_id': row['active_branch_id'],
      'branches': row['branches'] != null ? jsonDecode(row['branches'] as String) : null,
      'features': row['features'] != null ? jsonDecode(row['features'] as String) : null,
    };
  }

  static Future<void> updateAvatar(String base64Str) async {
    final db = await database;
    final user = await getUser();
    if (user == null) return;
    await db.update(
      'mst_user',
      {'avatar': base64Str, 'updated_at': DateTime.now().toIso8601String()},
    );
  }

  /// Update flag registrasi wajah user yang sedang login (mst_user).
  /// Dipanggil setelah registrasi wajah berhasil agar status tersinkron
  /// tanpa perlu login ulang.
  static Future<void> updateFaceRegistered(bool registered) async {
    final db = await database;
    await db.update(
      'mst_user',
      {'face_registered': registered ? 1 : 0, 'updated_at': DateTime.now().toIso8601String()},
    );
  }

  /// Hapus semua data user (dipakai saat logout)
  static Future<void> clearAll() async {
    final db = await database;
    await db.delete('mst_user');
  }
}
