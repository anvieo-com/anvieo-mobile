import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_service.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import 'pages/face_capture_page.dart';
import 'widgets/activation_summary.dart';

class ActivationPage extends StatefulWidget {
  const ActivationPage({super.key});

  @override
  State<ActivationPage> createState() => _ActivationPageState();
}

class _ActivationPageState extends State<ActivationPage> {
  static const _stepDetails = 0;
  static const _stepFace = 1;
  static const _stepDone = 2;

  int _currentStep = _stepDetails;
  final _formKey = GlobalKey<FormState>();
  final _nikController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _retypePasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureRetype = true;
  bool _isLoading = false;
  String? _tenantSchema;
  String? _activationToken;
  String _employeeName = '';

  /// NIK dan nomor HP yang wajahnya sudah tersimpan di server. Selama keduanya
  /// tidak berubah, mengoreksi email atau kata sandi tidak mengulang foto.
  (String, String)? _faceSavedFor;
  Uint8List? _facePhoto;

  String get _nik => _nikController.text.trim();
  String get _phone => _phoneController.text.trim();

  @override
  void dispose() {
    _nikController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _retypePasswordController.dispose();
    super.dispose();
  }

  Future<void> _nextStep() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      final firstInvalid = invalidFields.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (firstInvalid.mounted) {
          Scrollable.ensureVisible(
            firstInvalid.context,
            alignment: 0.2,
            duration: const Duration(milliseconds: 200),
          );
        }
      });
      return;
    }
    if (_activationToken != null && _faceSavedFor == (_nik, _phone)) {
      setState(() => _currentStep = _stepDone);
      return;
    }
    await _checkActivation();
  }

  Future<void> _checkActivation() async {
    setState(() => _isLoading = true);

    final phone = _phone;
    final nik = _nik;

    debugPrint('[ACTIVATE] Calling check-employee...');
    final checkResp = await authService.checkEmployee(phone, nik);

    if (!mounted) return;
    if (!checkResp.success) {
      setState(() => _isLoading = false);
      _showError(checkResp.code, checkResp.message);
      return;
    }

    final activateResp = await authService.activate(phone, nik);
    if (!mounted) return;
    final data = activateResp.data;
    final token = data is Map ? data['activation_token'] : null;
    final schema =
        (data is Map ? data['tenant_schema'] : null) ??
        checkResp.data?['tenant_schema'];
    if (!activateResp.success ||
        token is! String ||
        token.isEmpty ||
        schema is! String ||
        schema.isEmpty) {
      setState(() => _isLoading = false);
      _showError(
        activateResp.code,
        activateResp.success
            ? 'Respons aktivasi tidak valid. Silakan coba lagi.'
            : activateResp.message,
      );
      return;
    }
    setState(() {
      _isLoading = false;
      _tenantSchema = schema;
      _activationToken = token;
      _employeeName = data is Map ? (data['name'] ?? '').toString().trim() : '';
      _faceSavedFor = null;
      _facePhoto = null;
      _currentStep = _stepFace;
    });
  }

  void _showError(int code, String message) {
    String title;
    IconData icon;

    switch (code) {
      case 404:
        title = 'Tidak Terdaftar';
        icon = Icons.person_search_rounded;
        break;
      case 403:
        title = 'Tidak Aktif';
        icon = Icons.block_rounded;
        break;
      case 409:
        title = 'Sudah Terdaftar';
        icon = Icons.phone_android_rounded;
        break;
      case 423:
        title = 'Terkunci';
        icon = Icons.lock_clock_rounded;
        break;
      default:
        title = 'Aktivasi Gagal';
        icon = Icons.error_outline_rounded;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: AppColors.error),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Mengerti'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _prevStep() {
    if (_isLoading) return;
    if (_currentStep == _stepDetails) {
      Navigator.pop(context);
    } else {
      setState(() => _currentStep = _stepDetails);
    }
  }

  void _onFaceSaved(Uint8List? photo) {
    setState(() {
      _facePhoto = photo;
      _faceSavedFor = (_nik, _phone);
      _currentStep = _stepDone;
    });
  }

  /// Buat akun di server, lalu masuk ke aplikasi dengan sesi yang diterima.
  Future<void> _finishActivation() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final password = _passwordController.text;
    final resp = await authService.register(
      _activationToken!,
      _nik,
      password,
      _tenantSchema!,
      email: _emailController.text.trim(),
      activationPhoto: _facePhoto,
    );
    // Akun bisa sudah terbuat walau respons sebelumnya tidak sampai (timeout).
    // 409 juga dipakai untuk username bentrok, jadi pesannya ikut dicek.
    final alreadyRegistered =
        resp.code == 409 && resp.message.contains('already registered');
    if (!mounted) return;

    if (!resp.success && !alreadyRegistered) {
      final expired = resp.code == 401;
      setState(() {
        _isLoading = false;
        if (expired) {
          _activationToken = null;
          _faceSavedFor = null;
          _currentStep = _stepDetails;
        }
      });
      _showError(
        resp.code,
        expired
            ? 'Sesi aktivasi sudah berakhir. Silakan ulangi dari Data Diri.'
            : resp.message,
      );
      return;
    }

    var loggedIn = resp.data?.token != null;
    if (!loggedIn) {
      loggedIn = (await authService.login(
        _nik,
        password,
        activationPhoto: _facePhoto,
      )).success;
      if (!mounted) return;
    }
    if (loggedIn) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.main,
        (_) => false,
        arguments: {'fromLogin': true, 'activated': true},
      );
      return;
    }
    // Akun sudah aktif, hanya login otomatisnya yang gagal.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Akun Anda sudah aktif. Silakan login.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.login, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentStep == _stepDetails && !_isLoading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _prevStep();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: _currentStep == _stepFace
                        ? _buildFaceStep()
                        : _buildScrollingStep(),
                  ),
                ),
              ),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildScrollingStep() {
    return SingleChildScrollView(
      key: ValueKey(_currentStep),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildStepIndicator(),
          const SizedBox(height: 18),
          if (_currentStep == _stepDone)
            ActivationSummary(
              name: _employeeName,
              nik: _nik,
              phone: _phone,
              email: _emailController.text.trim(),
              photo: _facePhoto,
              onEdit: _isLoading ? null : _prevStep,
            )
          else
            _buildDetailsForm(),
        ],
      ),
    );
  }

  /// Kamera langsung menyala dan mengisi sisa layar, tanpa menggulir.
  Widget _buildFaceStep() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildStepIndicator(),
          const SizedBox(height: 16),
          Expanded(
            child: FaceCapturePage.activation(
              nik: _nik,
              activationToken: _activationToken!,
              onFaceSaved: _onFaceSaved,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepIndicator() {
    const labels = ['Data Diri', 'Wajah', 'Selesai'];
    const icons = [
      Icons.badge_outlined,
      Icons.face_outlined,
      Icons.flag_outlined,
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var step = 0; step < labels.length; step++) ...[
          if (step > 0)
            Expanded(
              child: Container(
                height: 1,
                margin: const EdgeInsets.only(top: 18),
                color: _currentStep >= step
                    ? AppColors.accent
                    : AppColors.border,
              ),
            ),
          Expanded(
            flex: 3,
            child: Semantics(
              selected: step == _currentStep,
              label:
                  '${labels[step]}, langkah ${step + 1} dari ${labels.length}',
              excludeSemantics: true,
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: step == _currentStep
                          ? AppColors.primary
                          : step < _currentStep
                          ? const Color(0xFFE8EFFA)
                          : AppColors.surface,
                      border: Border.all(
                        color: step <= _currentStep
                            ? Colors.transparent
                            : AppColors.border,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      step < _currentStep ? Icons.check_rounded : icons[step],
                      size: 18,
                      color: step == _currentStep
                          ? Colors.white
                          : AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    labels[step],
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: step == _currentStep
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontWeight: step == _currentStep
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDetailsForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCard([
            _buildField(
              controller: _nikController,
              label: 'NIK Karyawan',
              hint: 'Contoh: HTL-001',
              icon: Icons.badge_outlined,
              maxLength: 20,
              validator: (value) {
                final nik = value?.trim() ?? '';
                if (nik.isEmpty) return 'NIK wajib diisi';
                if (nik.length < 4) return 'NIK minimal 4 karakter';
                if (!RegExp(r'^[A-Za-z0-9_./-]+$').hasMatch(nik)) {
                  return 'NIK hanya boleh berisi huruf, angka, dan tanda - . / _';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            _buildField(
              controller: _phoneController,
              label: 'Nomor HP',
              hint: 'Contoh: 081234567890',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              maxLength: 20,
              validator: (value) {
                final phone = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
                if (phone.isEmpty) return 'Nomor HP wajib diisi';
                if (!RegExp(r'^\+?[0-9]+$').hasMatch(phone)) {
                  return 'Gunakan angka dan awalan + jika diperlukan';
                }
                if (phone.replaceFirst('+', '').length < 10) {
                  return 'Nomor HP minimal 10 digit';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            _buildField(
              controller: _emailController,
              label: 'Email (opsional)',
              hint: 'nama@contoh.com',
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              maxLength: 254,
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isNotEmpty &&
                    !RegExp(
                      r'^[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+$',
                    ).hasMatch(email)) {
                  return 'Masukkan alamat email yang valid';
                }
                return null;
              },
            ),
          ]),
          const SizedBox(height: 16),
          _buildCard([
            _buildField(
              controller: _passwordController,
              label: 'Kata sandi',
              hint: 'Minimal 4 karakter',
              icon: Icons.lock_outline_rounded,
              obscureText: _obscurePassword,
              sensitive: true,
              maxLength: 128,
              suffixIcon: _passwordToggle(
                _obscurePassword,
                () => setState(() => _obscurePassword = !_obscurePassword),
              ),
              validator: (value) {
                final password = value ?? '';
                if (password.trim().isEmpty) return 'Kata sandi wajib diisi';
                if (password.length < 4) return 'Kata sandi minimal 4 karakter';
                return null;
              },
            ),
            const SizedBox(height: 14),
            _buildField(
              controller: _retypePasswordController,
              label: 'Konfirmasi kata sandi',
              hint: 'Ketik ulang kata sandi',
              icon: Icons.lock_outline_rounded,
              obscureText: _obscureRetype,
              sensitive: true,
              maxLength: 128,
              textInputAction: TextInputAction.done,
              suffixIcon: _passwordToggle(
                _obscureRetype,
                () => setState(() => _obscureRetype = !_obscureRetype),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Konfirmasi kata sandi wajib diisi';
                }
                if (value != _passwordController.text) {
                  return 'Kata sandi tidak cocok';
                }
                return null;
              },
            ),
          ]),
        ],
      ),
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required int maxLength,
    required FormFieldValidator<String> validator,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
    TextInputAction textInputAction = TextInputAction.next,
    bool obscureText = false,
    bool sensitive = false,
    Widget? suffixIcon,
  }) {
    final radius = BorderRadius.circular(12);
    return TextFormField(
      controller: controller,
      enabled: !_isLoading,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      obscureText: obscureText,
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 14),
      autocorrect: false,
      enableSuggestions: !sensitive,
      maxLength: maxLength,
      validator: validator,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 13,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        prefixIcon: Icon(icon, size: 20),
        prefixIconColor: AppColors.accent,
        suffixIcon: suffixIcon,
        counterText: '',
        errorMaxLines: 3,
        filled: true,
        fillColor: AppColors.background,
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
      ),
    );
  }

  Widget _passwordToggle(bool obscureText, VoidCallback onPressed) {
    return IconButton(
      tooltip: obscureText ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
      icon: Icon(
        obscureText ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 20,
      ),
      onPressed: _isLoading ? null : onPressed,
    );
  }

  Widget _buildFooter() {
    final (label, busyLabel, icon, action) = _currentStep == _stepDone
        ? (
            'Selesai & Login',
            'Mengaktifkan akun…',
            Icons.login_rounded,
            _finishActivation,
          )
        : ('Selanjutnya', 'Memeriksa…', Icons.arrow_forward_rounded, _nextStep);
    final border = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  if (_currentStep != _stepDone) ...[
                    Expanded(
                      flex: 3,
                      child: OutlinedButton(
                        onPressed: _isLoading ? null : _prevStep,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          minimumSize: const Size(0, 50),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          side: const BorderSide(color: AppColors.border),
                          shape: border,
                        ),
                        child: const Text('Kembali'),
                      ),
                    ),
                  ],
                  if (_currentStep == _stepDetails) const SizedBox(width: 10),
                  if (_currentStep != _stepFace)
                    Expanded(
                      flex: 5,
                      child: FilledButton.icon(
                        onPressed: _isLoading ? null : action,
                        iconAlignment: IconAlignment.end,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(icon, size: 18),
                        label: Text(
                          _isLoading ? busyLabel : label,
                          textAlign: TextAlign.center,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 50),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: border,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
