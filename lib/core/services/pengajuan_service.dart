import 'package:dio/dio.dart';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_models.dart';

class PengajuanService {
  final _client = ApiClient.instance;

  Future<ApiResponse> getSummary() async {
    try {
      final response = await _client.dio.get(AppConfig.pengajuanSummary);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> listIjin({
    int page = 1,
    int perPage = 20,
    String? status,
    String? permissionType,
    String? excludeTypes,
  }) async {
    try {
      final queryParams = <String, dynamic>{
        'page': page,
        'per_page': perPage,
        if (status != null && status.isNotEmpty) 'status': status,
        if (permissionType != null && permissionType.isNotEmpty) 'permission_type': permissionType,
        if (excludeTypes != null && excludeTypes.isNotEmpty) 'exclude_types': excludeTypes,
      };
      final response = await _client.dio.get(
        AppConfig.pengajuanIjin,
        queryParameters: queryParams,
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> listCuti({int page = 1, int perPage = 20, String? status}) async {
    try {
      final queryParams = <String, dynamic>{
        'page': page,
        'per_page': perPage,
        if (status != null && status.isNotEmpty) 'status': status,
      };
      final response = await _client.dio.get(
        AppConfig.pengajuanCuti,
        queryParameters: queryParams,
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> createIjin({
    required String permissionType,
    required String date,
    required String reason,
    String? notes,
    String? attachmentPhoto,
    double? latitude,
    double? longitude,
    String? startTime,
    String? endTime,
  }) async {
    try {
      final data = <String, dynamic>{
        'permission_type': permissionType,
        'date': date,
        'reason': reason,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (attachmentPhoto != null && attachmentPhoto.isNotEmpty) 'attachment_photo': attachmentPhoto,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (startTime != null && startTime.isNotEmpty) 'start_time': startTime,
        if (endTime != null && endTime.isNotEmpty) 'end_time': endTime,
      };
      final response = await _client.dio.post(AppConfig.pengajuanIjin, data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> updateIjin({
    required String id,
    required String permissionType,
    required String date,
    required String reason,
    String? attachmentPhoto,
    double? latitude,
    double? longitude,
    String? startTime,
    String? endTime,
  }) async {
    try {
      final data = <String, dynamic>{
        'permission_type': permissionType,
        'date': date,
        'reason': reason,
        if (attachmentPhoto != null && attachmentPhoto.isNotEmpty) 'attachment_photo': attachmentPhoto,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (startTime != null && startTime.isNotEmpty) 'start_time': startTime,
        if (endTime != null && endTime.isNotEmpty) 'end_time': endTime,
      };
      final response = await _client.dio.put('${AppConfig.pengajuanIjin}/$id', data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> deleteIjin(String id) async {
    try {
      final response = await _client.dio.delete('${AppConfig.pengajuanIjin}/$id');
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> createCuti({
    required String leaveType,
    required String startDate,
    required String endDate,
    required String reason,
    String? notes,
  }) async {
    try {
      final data = <String, dynamic>{
        'leave_type': leaveType,
        'start_date': startDate,
        'end_date': endDate,
        'reason': reason,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      };
      final response = await _client.dio.post(AppConfig.pengajuanCuti, data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> updateCuti({
    required String id,
    required String leaveType,
    required String startDate,
    required String endDate,
    required String reason,
  }) async {
    try {
      final data = <String, dynamic>{
        'leave_type': leaveType,
        'start_date': startDate,
        'end_date': endDate,
        'reason': reason,
      };
      final response = await _client.dio.put('${AppConfig.pengajuanCuti}/$id', data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> deleteCuti(String id) async {
    try {
      final response = await _client.dio.delete('${AppConfig.pengajuanCuti}/$id');
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> getLeaveTypes() async {
    try {
      final response = await _client.dio.get(AppConfig.pengajuanMasterTipeCuti);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> getPermissionTypes() async {
    try {
      final response = await _client.dio.get(AppConfig.pengajuanMasterTipeIjin);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> getLeaveBalance({int? year}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (year != null) queryParams['year'] = year;
      final response = await _client.dio.get(
        AppConfig.pengajuanCutiBalance,
        queryParameters: queryParams.isEmpty ? null : queryParams,
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> getListIjin({int perPage = 20}) async {
    return listIjin(page: 1, perPage: perPage);
  }

  Future<ApiResponse> getListCuti({int perPage = 20}) async {
    return listCuti(page: 1, perPage: perPage);
  }

  Future<ApiResponse> getListTipeIjin() async {
    return getPermissionTypes();
  }
}

final pengajuanService = PengajuanService();
