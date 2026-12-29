import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/custom_text_field.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/routes/app_routes.dart';
import '../../core/auth/auth_service.dart';
import 'pages/face_capture_page.dart';

class ActivationPage extends StatefulWidget {
  const ActivationPage({super.key});

  @override
  State<ActivationPage> createState() => _ActivationPageState();
}

class _ActivationPageState extends State<ActivationPage> {
  static const _stepFace = 1;
  static const _stepDone = 2;

  int _currentStep = 0;
  final _formKey = GlobalKey<FormState>();
  final _nikController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _retypePasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureRetype = true;
  bool _isLoading = false;
  String? _tenantSchema;
  String? _activationToken;

  @override
  void dispose() {
    _nikController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _retypePasswordController.dispose();
    super.dispose();
  }

  Future<void> _nextStep() async {
    if (_currentStep == 0) {
      if (!_formKey.currentState!.validate()) return;
      await _checkActivation();
    }
  }

  Future<void> _checkActivation() async {
    setState(() => _isLoading = true);

    final phone = _phoneController.text.trim();
    final nik = _nikController.text.trim();

    debugPrint('[ACTIVATE] Calling check-employee...');
    final checkResp = await authService.checkEmployee(phone, nik);

    if (!mounted) return;
    if (!checkResp.success) {
      setState(() => _isLoading = false);
      _showError(checkResp.code, checkResp.message);
      return;
    }

    final checkData = checkResp.data;
    if (checkData != null && checkData['tenant_schema'] != null) {
      _tenantSchema = checkData['tenant_schema'] as String;
    }
    debugPrint('[ACTIVATE] ✓ Employee found — tenant: $_tenantSchema');

    final activateResp = await authService.activate(phone, nik);
    if (!mounted) return;
    setState(() => _isLoading = false);

    final data = activateResp.data;
    final token = data is Map ? data['activation_token'] as String? : null;
    if (!activateResp.success || token == null) {
      _showError(
        activateResp.code,
        activateResp.success ? 'Respons aktivasi tidak valid. Silakan coba lagi.' : activateResp.message,
      );
      return;
    }
    setState(() {
      _activationToken = token;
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
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(message, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    } else {
      Navigator.pop(context);
    }
  }

  void _openFaceCapture() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FaceCapturePage(
          nik: _nikController.text,
          activationToken: _activationToken,
          password: _passwordController.text,
          tenantSchema: _tenantSchema,
        ),
      ),
    ).then((result) {
      if (!mounted) return;
      if (result == true) {
        setState(() => _currentStep = _stepDone);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 8),
            _buildStepIndicator(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _buildCurrentStep(),
              ),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildStepIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Row(
        children: [
          _stepItem(0, 'Data Diri'),
          _stepLine(0),
          _stepItem(_stepFace, 'Wajah'),
          _stepLine(_stepFace),
          _stepItem(_stepDone, 'Selesai'),
        ],
      ),
    );
  }

  Widget _stepItem(int step, String label) {
    final isActive = _currentStep >= step;
    final isCurrent = _currentStep == step;
    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : AppColors.border,
            shape: BoxShape.circle,
            border: isCurrent
                ? Border.all(color: AppColors.primary, width: 2)
                : null,
          ),
          child: Center(
            child: isActive && !isCurrent
                ? const Icon(Icons.check, color: Colors.white, size: 14)
                : Text(
                    '${step + 1}',
                    style: TextStyle(
                      color: isActive ? Colors.white : AppColors.textHint,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            color: isActive ? AppColors.primary : AppColors.textHint,
          ),
        ),
      ],
    );
  }

  Widget _stepLine(int step) {
    final isActive = _currentStep > step;
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 16),
        color: isActive ? AppColors.primary : AppColors.border,
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case 0:
        return _buildDataDiriStep();
      case _stepFace:
        return _buildBiometricStep();
      case _stepDone:
        return _buildSuccessStep();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildDataDiriStep() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomTextField(
            controller: _nikController,
            label: 'NIK Karyawan',
            hint: 'Masukkan NIK Anda',
            prefixIcon: Icons.badge_outlined,
            keyboardType: TextInputType.text,
            maxLength: 20,
            validator: (value) {
              final nik = value?.trim() ?? '';
              if (nik.isEmpty) return 'NIK tidak boleh kosong';
              if (nik.length < 4) return 'NIK minimal 4 karakter';
              // NIK hotel memuat huruf dan tanda hubung, mis. HTL-001.
              if (!RegExp(r'^[A-Za-z0-9_./-]+$').hasMatch(nik)) {
                return 'NIK hanya boleh huruf, angka, dan tanda - . / _';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          CustomTextField(
            controller: _phoneController,
            label: 'Nomor HP',
            hint: 'Contoh: 081234567890',
            prefixIcon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            maxLength: 15,
            validator: (value) {
              if (value == null || value.isEmpty) return 'Nomor HP tidak boleh kosong';
              if (value.length < 10) return 'Nomor HP minimal 10 digit';
              return null;
            },
          ),
          const SizedBox(height: 12),
          CustomTextField(
            controller: _passwordController,
            label: 'Password',
            hint: 'Buat password (min 4 karakter)',
            prefixIcon: Icons.lock_outline,
            obscureText: _obscurePassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.textHint,
                size: 18,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return 'Password tidak boleh kosong';
              if (value.length < 4) return 'Password minimal 4 karakter';
              return null;
            },
          ),
          const SizedBox(height: 12),
          CustomTextField(
            controller: _retypePasswordController,
            label: 'Retype Password',
            hint: 'Ketik ulang password Anda',
            prefixIcon: Icons.lock_outline,
            obscureText: _obscureRetype,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureRetype
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.textHint,
                size: 18,
              ),
              onPressed: () =>
                  setState(() => _obscureRetype = !_obscureRetype),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return 'Password tidak boleh kosong';
              if (value != _passwordController.text) return 'Password tidak cocok';
              return null;
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildBiometricStep() {
    return Column(
      children: [
        const SizedBox(height: 40),
        Container(
          width: 130,
          height: 130,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.face_rounded,
            size: 56,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Verifikasi Wajah',
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Posisikan wajah Anda di depan kamera\nuntuk pengambilan data wajah.',
          style: Theme.of(context).textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        CustomButton(
          text: 'Mulai Verifikasi',
          icon: Icons.face_rounded,
          onPressed: _openFaceCapture,
        ),
        const SizedBox(height: 12),
        CustomButton(
          text: 'Kembali',
          isOutlined: true,
          onPressed: () => setState(() => _currentStep = 0),
        ),
      ],
    );
  }

  Widget _buildSuccessStep() {
    return Column(
      children: [
        const SizedBox(height: 24),
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_circle_rounded,
            size: 50,
            color: AppColors.success,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Aktivasi Berhasil!',
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Akun Anda telah berhasil diaktifkan.\nSilakan login untuk melanjutkan.',
          style: Theme.of(context).textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        CustomButton(
          text: 'Login Sekarang',
          icon: Icons.login_rounded,
          onPressed: () {
            Navigator.pushReplacementNamed(context, AppRoutes.login);
          },
        ),
      ],
    );
  }

  Widget _buildFooter() {
    if (_currentStep >= 1) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 6,
            offset: Offset(0, -1),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: CustomButton(
              text: 'Kembali',
              isOutlined: true,
              onPressed: _prevStep,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: CustomButton(
              text: 'Selanjutnya',
              isLoading: _isLoading,
              onPressed: _nextStep,
            ),
          ),
        ],
      ),
    );
  }
}
