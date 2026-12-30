import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_models.dart';
import '../database/user_database.dart';

/// Satu wilayah (cabang) yang boleh dipakai karyawan.
class WorkBranch {
  final String id;
  final String nama;
  final String? alamat;
  final bool isHome;

  /// false = wilayah hanya boleh dilihat, bukan tempat absen.
  final bool canAttend;

  /// Hari terakhir akses tambahan, atau null bila tanpa batas.
  final DateTime? validUntil;

  const WorkBranch({
    required this.id,
    required this.nama,
    this.alamat,
    this.isHome = false,
    this.canAttend = true,
    this.validUntil,
  });

  factory WorkBranch.fromJson(Map<String, dynamic> json) => WorkBranch(
        id: json['id']?.toString() ?? '',
        nama: json['nama']?.toString() ?? '',
        alamat: json['alamat']?.toString(),
        isHome: json['is_home'] == true,
        canAttend: json['can_attend'] == true,
        validUntil: DateTime.tryParse(json['valid_until']?.toString() ?? ''),
      );
}

/// Nama fitur dari server (`features`), sama dengan yang diatur di portal.
abstract final class AppFeature {
  static const attendance = 'attendance';
  static const leave = 'leave';
  static const permit = 'permit';
  static const kpi = 'kpi';
  static const announcements = 'announcements';
  static const approval = 'approval';
}

/// Role, wilayah, dan fitur akun, dihitung server lalu disalin ke SQLite.
class BranchAccess {
  final String? roleNama;
  final String? activeId;

  /// Kosong bila server belum mengenal wilayah; aplikasi lalu berjalan seperti semula.
  final List<WorkBranch> branches;

  /// Fitur yang dibuka role. Hanya untuk menampilkan menu; server tetap memeriksa tiap permintaan.
  final Map<String, bool> features;

  const BranchAccess({this.roleNama, this.activeId, this.branches = const [], this.features = const {}});

  /// Server lama tidak mengirim fitur: semua menu tampil seperti semula, kecuali persetujuan.
  bool can(String feature) => features[feature] ?? feature != AppFeature.approval;

  /// Dari respons API maupun dari [UserDatabase.getUser]; bentuknya sama.
  factory BranchAccess.fromMap(Map<String, dynamic>? map) {
    final role = map?['role'];
    final branches = map?['branches'];
    final features = map?['features'];
    return BranchAccess(
      roleNama: role is Map ? role['nama']?.toString() : null,
      activeId: map?['active_branch_id']?.toString(),
      branches: [
        if (branches is List)
          for (final item in branches)
            if (item is Map) WorkBranch.fromJson(Map<String, dynamic>.from(item)),
      ],
      features: {
        if (features is Map)
          for (final entry in features.entries) entry.key.toString(): entry.value == true,
      },
    );
  }

  WorkBranch? find(String? id) {
    for (final branch in branches) {
      if (branch.id == id) return branch;
    }
    return null;
  }

  WorkBranch? get active => find(activeId);

  bool get canSwitch => branches.length > 1;

  /// Penjelasan bila tempat absen dari server ([branchId]) bukan wilayah aktif.
  String? attendanceNote(String? branchId, {required bool locked}) {
    final active = this.active;
    if (active == null || branchId == null || branchId == active.id) return null;
    final place = find(branchId)?.nama ?? (locked ? 'tempat Anda masuk' : 'lokasi utama');
    return locked
        ? 'Absensi Anda masih berjalan di $place. Absen pulang tetap di sana.'
        : '${active.nama} hanya untuk dilihat. Absen tetap di $place.';
  }
}

/// Wilayah kerja: hak akses selalu diputuskan server, SQLite hanya salinannya.
class BranchService {
  final _client = ApiClient.instance;

  /// Naik tiap kali wilayah diganti, supaya jawaban daftar yang diminta
  /// sebelumnya tidak menimpa pilihan baru.
  int _switches = 0;

  /// Wilayah aktif terakhir yang tersimpan; halaman yang datanya bergantung
  /// pada wilayah mendengarkannya untuk memuat ulang.
  final activeBranchId = ValueNotifier<String?>(null);

  /// Akses terakhir yang tersimpan; tab utama mengikutinya.
  final access = ValueNotifier<BranchAccess>(const BranchAccess());

  Future<BranchAccess> load() async {
    final access = BranchAccess.fromMap(await UserDatabase.getUser());
    this.access.value = access;
    activeBranchId.value = access.activeId;
    return access;
  }

  /// Ambil daftar wilayah terbaru, mis. setelah aksesnya diubah admin.
  Future<ApiResponse<BranchAccess>> refresh() {
    final startedAt = _switches;
    return _send(
      () => _client.dio.get(AppConfig.branches),
      isCurrent: () => startedAt == _switches,
    );
  }

  /// Pindah wilayah. SQLite baru berubah setelah server menyetujuinya.
  Future<ApiResponse<BranchAccess>> switchTo(String branchId) {
    _switches++;
    return _send(() => _client.dio.put(AppConfig.activeBranch, data: {'branch_id': branchId}));
  }

  Future<ApiResponse<BranchAccess>> _send(
    Future<Response<dynamic>> Function() request, {
    bool Function()? isCurrent,
  }) async {
    try {
      final body = (await request()).data;
      final data = body is Map ? body['data'] : null;
      if (body is! Map || body['success'] != true || data is! Map || data['branches'] is! List) {
        return ApiResponse(success: false, code: 500, message: 'Jawaban server tidak dikenali.');
      }
      if (isCurrent == null || isCurrent()) {
        await UserDatabase.saveBranchAccess(Map<String, dynamic>.from(data));
      }
      return ApiResponse(
        success: true,
        code: 200,
        message: body['message']?.toString() ?? '',
        data: await load(),
      );
    } on DioException catch (e) {
      return ApiResponse.fromDioError(e);
    } catch (_) {
      return ApiResponse(success: false, code: 500, message: 'Wilayah gagal disimpan di perangkat.');
    }
  }
}

final branchService = BranchService();
