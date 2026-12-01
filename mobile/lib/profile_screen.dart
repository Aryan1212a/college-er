import 'package:flutter/material.dart';

import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.api, this.showAppBar = true});
  final ApiClient api;
  final bool showAppBar;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  late Future<Map<String, dynamic>> _profile;
  bool _saving = false;
  bool _showPasswords = false;
  bool _resetOpen = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _profile = _loadProfile();
  }

  Future<Map<String, dynamic>> _loadProfile() async =>
      await widget.api.get('/api/v1/auth/me') as Map<String, dynamic>;

  Future<void> _changePassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.post('/api/v1/auth/change-password', {
        'current_password': _currentPassword.text,
        'new_password': _newPassword.text,
      });
      _currentPassword.clear();
      _newPassword.clear();
      _confirmPassword.clear();
      if (mounted) {
        setState(() => _resetOpen = false);
        showSuccessSnackBar(context, 'Password updated');
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.showAppBar ? AppBar(title: const Text('My Profile')) : null,
    body: FutureBuilder<Map<String, dynamic>>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorState(
            message: snapshot.error.toString(),
            onRetry: () => setState(() => _profile = _loadProfile()),
          );
        }
        if (!snapshot.hasData) return const LoadingState();
        final user = snapshot.data!;
        final name = user['full_name']?.toString() ?? 'College user';
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF253D70), Color(0xFF18243D)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    padding: const EdgeInsets.all(24),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 34,
                          backgroundColor: Colors.white.withValues(alpha: .14),
                          child: Text(
                            name.trim().isEmpty
                                ? '?'
                                : name.trim()[0].toUpperCase(),
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                user['email']?.toString() ?? '',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: Colors.white70),
                              ),
                              const SizedBox(height: 10),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(
                                  Icons.verified_user_outlined,
                                  size: 16,
                                ),
                                label: Text('${user['role']}'.toUpperCase()),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader('Account information'),
                Card(
                  child: Column(
                    children: [
                      _ProfileDetail(
                        icon: Icons.badge_outlined,
                        label: 'Account ID',
                        value: '${user['id']}',
                      ),
                      const Divider(height: 1),
                      _ProfileDetail(
                        icon: Icons.mail_outline,
                        label: 'Email',
                        value: user['email']?.toString() ?? '—',
                      ),
                      const Divider(height: 1),
                      _ProfileDetail(
                        icon: Icons.shield_outlined,
                        label: 'Status',
                        value: user['active'] == true ? 'Active' : 'Inactive',
                      ),
                      if (user['student_number'] != null) ...[
                        const Divider(height: 1),
                        _ProfileDetail(
                          icon: Icons.numbers_outlined,
                          label: 'Student number',
                          value: '${user['student_number']}',
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const SectionHeader('Security'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_reset_outlined),
                        title: const Text('Reset password'),
                        subtitle: const Text('Change your account password'),
                        trailing: Icon(
                          _resetOpen ? Icons.expand_less : Icons.chevron_right,
                        ),
                        onTap: () => setState(() => _resetOpen = !_resetOpen),
                      ),
                      if (_resetOpen)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            0,
                            AppSpacing.lg,
                            AppSpacing.lg,
                          ),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Update password',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  'Choose a new password with at least 8 characters.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppColors.muted),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                _passwordField(
                                  _currentPassword,
                                  'Current password',
                                ),
                                const SizedBox(height: AppSpacing.md),
                                _passwordField(_newPassword, 'New password'),
                                const SizedBox(height: AppSpacing.md),
                                _passwordField(
                                  _confirmPassword,
                                  'Confirm new password',
                                  validator: (value) =>
                                      value != _newPassword.text
                                      ? 'Passwords do not match'
                                      : null,
                                ),
                                if (_error != null) ...[
                                  const SizedBox(height: AppSpacing.md),
                                  Text(
                                    _error!,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.lg),
                                FilledButton.icon(
                                  onPressed: _saving ? null : _changePassword,
                                  icon: _saving
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.lock_reset_outlined),
                                  label: Text(
                                    _saving ? 'Updating…' : 'Update password',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _passwordField(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    obscureText: !_showPasswords,
    enabled: !_saving,
    validator:
        validator ??
        (value) {
          if (value == null || value.isEmpty) return 'Required';
          if (label == 'New password' && value.length < 8) {
            return 'Use at least 8 characters';
          }
          return null;
        },
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: _showPasswords ? 'Hide passwords' : 'Show passwords',
        onPressed: () => setState(() => _showPasswords = !_showPasswords),
        icon: Icon(
          _showPasswords
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
        ),
      ),
    ),
  );
}

class _ProfileDetail extends StatelessWidget {
  const _ProfileDetail({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: AppColors.primary),
    title: Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
    ),
    subtitle: Text(value, style: Theme.of(context).textTheme.bodyLarge),
  );
}
