import 'package:dio/dio.dart';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_models.dart';
import '../../features/kpi/models/kpi_models.dart';

class KpiService {
  final _client = ApiClient.instance;

  Future<ApiResponse<KpiDashboard>> getPersonalKpi({int? year}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (year != null) queryParams['year'] = year;

      final response = await _client.dio.get(
        AppConfig.kpiPersonal,
        queryParameters: queryParams.isEmpty ? null : queryParams,
      );

      final Map<String, dynamic> json = response.data is Map<String, dynamic>
          ? response.data as Map<String, dynamic>
          : <String, dynamic>{};

      final success = json['success'] == true;
      final code = (json['code'] as num?)?.toInt() ?? 0;
      final message = json['message']?.toString() ?? '';

      if (!success) {
        return ApiResponse<KpiDashboard>(success: false, code: code, message: message);
      }

      final dataJson = json['data'];
      if (dataJson is! Map<String, dynamic>) {
        return ApiResponse<KpiDashboard>(
          success: false,
          code: code,
          message: 'Data KPI tidak valid',
        );
      }

      return ApiResponse<KpiDashboard>(
        success: true,
        code: code,
        message: message,
        data: KpiDashboard.fromJson(dataJson),
      );
    } on DioException catch (e) {
      return ApiResponse<KpiDashboard>(
        success: false,
        code: e.response?.statusCode ?? 500,
        message: e.message ?? 'Gagal memuat KPI',
      );
    } catch (e) {
      return ApiResponse<KpiDashboard>(
        success: false,
        code: 500,
        message: 'Terjadi kesalahan: $e',
      );
    }
  }
}

final kpiService = KpiService();
