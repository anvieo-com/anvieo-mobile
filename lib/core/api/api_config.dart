class AppConfig {
  AppConfig._();

  // ──────────────────────────────────────────────
  // SERVER
  // ──────────────────────────────────────────────
  //static const String baseUrl = 'http://192.168.0.187:8000';
  static const String baseUrl = 'https://apix.anvieo.com';
  static const String apiPrefix = '/api/v1';

  // ──────────────────────────────────────────────
  // SECURITY HEADERS (wajib di setiap request)
  // ──────────────────────────────────────────────
  static const String apiKeyHeader = 'X-API-Key';
  static const String timestampHeader = 'X-Timestamp';
  static const String apiKey = String.fromEnvironment('ANVIEO_API_KEY');
  static const int timestampToleranceSeconds = 30;

  // ──────────────────────────────────────────────
  // TIMEOUT
  // ──────────────────────────────────────────────
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);

  // ──────────────────────────────────────────────
  // AUTH ENDPOINTS
  // ──────────────────────────────────────────────
  static const String checkEmployee = '$apiPrefix/auth/check-employee';
  static const String activate = '$apiPrefix/auth/activate';
  static const String register = '$apiPrefix/auth/register';
  static const String login = '$apiPrefix/auth/login';
  static const String logout = '$apiPrefix/auth/logout';
  static const String refreshToken = '$apiPrefix/auth/refresh-token';
  static const String me = '$apiPrefix/auth/me';
  static const String avatar = '$apiPrefix/auth/avatar';
  static const String tenantInfo = '$apiPrefix/auth/tenant-info';
  static const String forgotPasswordSendOtp = '$apiPrefix/auth/forgot-password/send-otp';
  static const String forgotPasswordVerifyOtp = '$apiPrefix/auth/forgot-password/verify-otp';
  static const String changePassword = '$apiPrefix/auth/change-password';

  // ──────────────────────────────────────────────
  // FACE ENDPOINTS
  // ──────────────────────────────────────────────
  static const String faceRegister = '$apiPrefix/auth/face/register';
  static const String faceVerify = '$apiPrefix/auth/face/verify';
  static const String faceTemplates = '$apiPrefix/auth/face/templates';

  // ──────────────────────────────────────────────
  // SHIFT ENDPOINTS
  // ──────────────────────────────────────────────
  static const String shiftMyShift = '$apiPrefix/shift/my-shift';
  static const String shiftSchedule = '$apiPrefix/shift/schedule';
  static const String shiftAllShifts = '$apiPrefix/shift/all-shifts';
  static const String shiftMyGroups = '$apiPrefix/shift/my-groups';
  static const String shiftSwapRequests = '$apiPrefix/shift/swap-requests';
  static const String shiftSwapRequest = '$apiPrefix/shift/swap-request';

  // ──────────────────────────────────────────────
  // ATTENDANCE ENDPOINTS
  // ──────────────────────────────────────────────
  static const String attendanceToday = '$apiPrefix/attendance/today';
  static const String attendanceLocations = '$apiPrefix/attendance/locations';
  static const String attendanceHistory = '$apiPrefix/attendance/history';
  static const String attendanceClockIn = '$apiPrefix/attendance/clock-in';
  static const String attendanceClockOut = '$apiPrefix/attendance/clock-out';
  static const String attendanceBreakStart = '$apiPrefix/attendance/break-start';
  static const String attendanceBreakEnd = '$apiPrefix/attendance/break-end';
  static const String attendanceRequestLocation = '$apiPrefix/attendance/request-location';
  static const String attendanceCheckLocation = '$apiPrefix/attendance/request-location/check';
  static const String attendanceCorrectionOptions = '$apiPrefix/attendance/correction-options';
  static const String attendanceCorrectionRequests = '$apiPrefix/attendance/correction-requests';

  /// Radius absensi bawaan (meter): diusulkan saat mengajukan titik baru, dan
  /// dipakai bila server tidak menyebut radius sebuah titik.
  static const double defaultAttendanceRadius = 20;

  // ──────────────────────────────────────────────
  // PENGAJUAN ENDPOINTS (Ijin & Cuti)
  // ──────────────────────────────────────────────
  static const String pengajuanSummary = '$apiPrefix/pengajuan/summary';
  static const String pengajuanIjin = '$apiPrefix/pengajuan/ijin';
  static const String pengajuanCuti = '$apiPrefix/pengajuan/cuti';
  static const String pengajuanCutiHitung = '$apiPrefix/pengajuan/cuti/hitung';
  static const String pengajuanCutiBalance = '$apiPrefix/pengajuan/cuti-balance';
  static const String pengajuanMasterTipeIjin = '$apiPrefix/pengajuan/master/tipe-ijin';
  static const String pengajuanMasterTipeCuti = '$apiPrefix/pengajuan/master/tipe-cuti';
  static const String announcements = '$apiPrefix/announcements';

  // ──────────────────────────────────────────────
  // KPI ENDPOINTS
  // ──────────────────────────────────────────────
  static const String kpiPersonal = '$apiPrefix/kpi/personal';

  // ──────────────────────────────────────────────
  // APP INFO
  // ──────────────────────────────────────────────
  static const String appName = 'Anvieo ESS';
  static const String appVersion = '1.0.0';

  // ──────────────────────────────────────────────
  // STORAGE KEYS
  // ──────────────────────────────────────────────
  static const String keyAccessToken = 'access_token';
  static const String keyRefreshToken = 'refresh_token';
  static const String keyUserId = 'user_id';
  static const String keyUsername = 'username';
  static const String keyEmployeeId = 'employee_id';
  static const String keyNik = 'nik';
  static const String keyCabangNama = 'cabang_nama';
  static const String keyUnitBisnisNama = 'unit_bisnis_nama';
  static const String keyGudangNama = 'gudang_nama';
  static const String keyWilayahNama = 'wilayah_nama';
  static const String keyUnitBisnisId = 'unit_bisnis_id';
  static const String keyWilayahId = 'wilayah_id';
  static const String keyCabangId = 'cabang_id';
  static const String keyTenantSchema = 'tenant_schema';
}
