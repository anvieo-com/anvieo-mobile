import 'package:dio/dio.dart';

import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_models.dart';

/// Cuti atau ijin bawahan yang menunggu keputusan pengguna ini.
class ApprovalItem {
  final String id;

  /// `cuti` atau `ijin`; bagian dari alamat API-nya.
  final String kind;
  final String title;
  final String employeeName;
  final String empNumber;
  final DateTime? start;
  final DateTime? end;
  final String? startTime;
  final String? endTime;
  final int? totalDays;
  final String reason;
  final bool hasAttachment;

  /// Langkah ke berapa dari alur berjenjang; null bila tidak memakai alur.
  final int? step;
  final int? totalSteps;

  const ApprovalItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.employeeName,
    required this.empNumber,
    this.start,
    this.end,
    this.startTime,
    this.endTime,
    this.totalDays,
    this.reason = '',
    this.hasAttachment = false,
    this.step,
    this.totalSteps,
  });

  factory ApprovalItem.fromJson(Map<String, dynamic> json) => ApprovalItem(
        id: json['id']?.toString() ?? '',
        kind: json['kind']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        employeeName: json['employee_name']?.toString() ?? '-',
        empNumber: json['emp_number']?.toString() ?? '',
        start: DateTime.tryParse(json['start_date']?.toString() ?? ''),
        end: DateTime.tryParse(json['end_date']?.toString() ?? ''),
        startTime: json['start_time']?.toString(),
        endTime: json['end_time']?.toString(),
        totalDays: json['total_days'] is int ? json['total_days'] as int : null,
        reason: json['reason']?.toString() ?? '',
        hasAttachment: json['has_attachment'] == true,
        step: json['step'] is int ? json['step'] as int : null,
        totalSteps: json['total_steps'] is int ? json['total_steps'] as int : null,
      );

  bool get isLeave => kind == 'cuti';
}

class ApprovalService {
  final _client = ApiClient.instance;

  Future<ApiResponse<List<ApprovalItem>>> list() => _send(
        () => _client.dio.get(AppConfig.approvals),
        (data) => [
          for (final item in data['items'] as List) ApprovalItem.fromJson(Map<String, dynamic>.from(item as Map)),
        ],
      );

  /// Isi lampiran: gambar base64 atau alamat berkas.
  Future<ApiResponse<String>> attachment(ApprovalItem item) => _send(
        () => _client.dio.get('${AppConfig.approvals}/${item.kind}/${item.id}/attachment'),
        (data) => data['attachment']?.toString() ?? '',
      );

  /// Hasilnya `approved`, `rejected`, atau `pending` bila masih ada penyetuju berikutnya.
  Future<ApiResponse<String>> decide(ApprovalItem item, {required bool approve}) => _send(
        () => _client.dio.post(
          '${AppConfig.approvals}/${item.kind}/${item.id}/decision',
          data: {'action': approve ? 'approve' : 'reject'},
        ),
        (data) => data['status'].toString(),
      );

  Future<ApiResponse<T>> _send<T>(
    Future<Response<dynamic>> Function() request,
    T Function(Map<String, dynamic> data) parse,
  ) async {
    try {
      final body = (await request()).data as Map;
      return ApiResponse(
        success: true,
        code: 200,
        message: body['message']?.toString() ?? '',
        data: parse(Map<String, dynamic>.from(body['data'] as Map)),
      );
    } on DioException catch (e) {
      return ApiResponse.fromDioError(e);
    } catch (_) {
      return ApiResponse(success: false, code: 500, message: 'Jawaban server tidak dikenali.');
    }
  }
}

final approvalService = ApprovalService();
