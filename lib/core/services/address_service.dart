import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Mencari alamat sebuah koordinat lewat Nominatim (OpenStreetMap): gratis,
/// tanpa kunci API, dan sama dengan yang dipakai portal.
///
/// Aturan pemakaiannya: paling banyak satu permintaan per detik, aplikasi
/// menyebut namanya, dan sumbernya dicantumkan. Jadi panggil sekali per titik
/// yang dipilih, jangan setiap kali peta digeser.
class AddressService {
  /// Dio sendiri, bukan ApiClient: token dan API key hotel tidak boleh ikut
  /// terkirim ke pihak ketiga.
  AddressService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
              // Browser melarang User-Agent diganti dan mengirim Referer sendiri.
              headers: kIsWeb ? null : {'User-Agent': 'com.envieo.ess'},
            ));

  final Dio _dio;

  static const String _reverseUrl = 'https://nominatim.openstreetmap.org/reverse';

  /// Batas panjang alamat di server.
  static const int maxLength = 500;

  /// Alamat titik itu, atau null bila tidak ditemukan atau layanannya gagal.
  Future<String?> addressOf(double lat, double lng) async {
    try {
      final response = await _dio.get<dynamic>(_reverseUrl, queryParameters: {
        'format': 'jsonv2',
        'lat': lat,
        'lon': lng,
        'zoom': 18,
        'accept-language': 'id',
      });
      final body = response.data;
      final address = body is Map ? body['display_name']?.toString().trim() ?? '' : '';
      if (address.isEmpty) return null;
      return address.length > maxLength ? address.substring(0, maxLength) : address;
    } on DioException {
      return null;
    }
  }
}

AddressService addressService = AddressService();
