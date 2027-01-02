import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_service.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';

/// Wajib setelah masuk dengan password sementara dari HR. Setelah tersimpan,
/// pengguna langsung dimasukkan dengan password barunya.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({
    super.key,
    required this.username,
    required this.temporaryPassword,
    required this.accessToken,
  });

  final String username;
  final String temporaryPassword;
  final String accessToken;

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  static const _minLength = 6;

  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.trim() != password) return 'Password tidak boleh diawali atau diakhiri spasi';
    if (password.length < _minLength) return 'Password minimal $_minLength karakter';
    if (password == widget.temporaryPassword) return 'Jangan memakai password sementara';
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });

    final changed = await authService.changePassword(
      widget.temporaryPassword,
      _password.text,
      accessToken: widget.accessToken,
    );
    if (!mounted) return;
    if (!changed.success) {
      setState(() {
        _saving = false;
        _error = changed.message;
      });
      return;
    }

    final login = await authService.login(widget.username, _password.text);
    if (!mounted) return;
    if (login.success) {
      Navigator.pushNamedAndRemoveUntil(context, AppRoutes.main, (_) => false, arguments: {'fromLogin': true});
      return;
    }
    // Password sudah berganti, hanya masuknya yang gagal: jangan minta menggantinya lagi.
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Password baru tersimpan. Silakan masuk dengan password baru Anda.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Buat Password Baru')),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'Password Anda baru direset HR. Buat password baru yang hanya Anda ketahui untuk melanjutkan.',
                  style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Password baru',
                    helperText: 'Minimal $_minLength karakter',
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Tampilkan password' : 'Sembunyikan password',
                      icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: _validatePassword,
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _confirmation,
                  obscureText: _obscure,
                  enabled: !_saving,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _save(),
                  decoration: const InputDecoration(labelText: 'Ulangi password baru'),
                  validator: (value) => value == _password.text ? null : 'Password tidak sama',
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, style: const TextStyle(fontSize: 13, color: AppColors.error)),
                ],
                const SizedBox(height: 28),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Menyimpan...' : 'Simpan dan masuk'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
