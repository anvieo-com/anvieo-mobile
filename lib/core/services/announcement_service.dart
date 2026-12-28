import 'package:dio/dio.dart';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_models.dart';

class AnnouncementService {
  final _client = ApiClient.instance;

  Future<ApiResponse> getAnnouncements({required int limit}) async {
    try {
      final response = await _client.dio.get(
        AppConfig.announcements,
        queryParameters: {'limit': limit},
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }
}

final announcementService = AnnouncementService();
