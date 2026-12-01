import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'services/api_client.dart';
import 'admin_dashboard.dart';
import 'student_dashboard.dart';
import 'faculty_dashboard.dart';
import 'profile_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

final api = ApiClient();
const _secureStorage = FlutterSecureStorage();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    api.token = await _secureStorage.read(key: 'access_token');
  } catch (_) {
    // A secure-storage failure should not prevent a fresh sign-in.
  }
  runApp(const CollegeErpApp());
}

class CollegeErpApp extends StatelessWidget {
  const CollegeErpApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'College ERP',
    theme: AppTheme.dark,
    home: api.token == null ? const LoginScreen() : const HomeScreen(),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _collegeCode = TextEditingController(text: 'DEMO');
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  bool _rememberLogin = false;
  String? _error;

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result =
          await api.post('/api/v1/auth/login', {
                'college_code': _collegeCode.text.trim(),
                'email': _email.text.trim(),
                'password': _password.text,
              })
              as Map<String, dynamic>;
      final token = result['access_token'] as String;
      if (_rememberLogin) {
        await _secureStorage.write(key: 'access_token', value: token);
      } else {
        await _secureStorage.delete(key: 'access_token');
      }
      api.token = token;
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _collegeCode.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth < 400
            ? AppSpacing.lg
            : AppSpacing.xl;
        final verticalPadding = constraints.maxHeight < 640
            ? AppSpacing.md
            : AppSpacing.xl;

        return SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(
                      constraints.maxWidth < 360
                          ? AppSpacing.lg
                          : AppSpacing.xl,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                              child: Image.asset(
                                'assets/branding/acadian_app_icon.png',
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                semanticLabel: 'College ERP app icon',
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          const PageHeader(
                            title: 'Welcome back',
                            subtitle: 'Sign in to continue',
                            centered: true,
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          _loginField(
                            controller: _collegeCode,
                            hint: 'College code',
                            icon: Icons.account_balance_outlined,
                            validator: _required,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _loginField(
                            controller: _email,
                            hint: 'Email',
                            icon: Icons.mail_outline_rounded,
                            keyboardType: TextInputType.emailAddress,
                            validator: _required,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _loginField(
                            controller: _password,
                            hint: 'Password',
                            icon: Icons.lock_outline_rounded,
                            validator: _required,
                            obscureText: !_showPassword,
                            suffixIcon: IconButton(
                              tooltip: _showPassword
                                  ? 'Hide password'
                                  : 'Show password',
                              onPressed: () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _rememberLogin,
                            onChanged: _busy
                                ? null
                                : (value) => setState(
                                    () => _rememberLogin = value ?? false,
                                  ),
                            title: const Text('Remember me on this device'),
                            controlAffinity: ListTileControlAffinity.leading,
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () =>
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Contact your college administrator to reset your password.',
                                      ),
                                    ),
                                  ),
                              child: const Text('Forgot Password?'),
                            ),
                          ),
                          if (_error != null) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.md,
                              ),
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                          SizedBox(
                            height: 52,
                            child: FilledButton(
                              onPressed: _busy ? null : _login,
                              child: Text(_busy ? 'Signing in…' : 'Login'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _loginField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required String? Function(String?) validator,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffixIcon,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    obscureText: obscureText,
    validator: validator,
    decoration: InputDecoration(
      labelText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
    ),
  );

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<_DashboardData> _data = _load();

  Future<_DashboardData> _load() async {
    final user = await api.get('/api/v1/auth/me') as Map<String, dynamic>;
    final role = user['role'];
    final isManager = role == 'admin' || role == 'registrar';
    final isStudent = role == 'student';
    final results = await Future.wait([
      api.get('/api/v1/departments'),
      api.get('/api/v1/courses'),
      api.get('/api/v1/offerings'),
      api.get('/api/v1/notices'),
      isManager ? api.get('/api/v1/users') : Future.value([]),
      isStudent ? api.get('/api/v1/me/programs') : api.get('/api/v1/programs'),
      isStudent ? api.get('/api/v1/me/schedule') : Future.value([]),
      isStudent ? api.get('/api/v1/me/grades') : Future.value([]),
      isStudent ? api.get('/api/v1/me/invoices') : Future.value([]),
      isStudent ? api.get('/api/v1/me/attendance') : Future.value([]),
      isManager ? api.get('/api/v1/terms') : Future.value([]),
      isManager ? api.get('/api/v1/colleges') : Future.value([]),
      isManager ? api.get('/api/v1/invoices') : Future.value([]),
    ]);
    return _DashboardData(
      user: user,
      departments: results[0] as List,
      courses: results[1] as List,
      offerings: results[2] as List,
      notices: results[3] as List,
      users: results[4] as List,
      programs: results[5] as List,
      schedule: results[6] as List,
      grades: results[7] as List,
      invoices: (isManager ? results[12] : results[8]) as List,
      attendance: results[9] as List,
      terms: results[10] as List,
      colleges: results[11] as List,
    );
  }

  void _retryLoad() => setState(() => _data = _load());

  Future<void> _logout() async {
    api.token = null;
    try {
      await _secureStorage.delete(key: 'access_token');
    } catch (_) {
      // Keep sign-out available even if secure storage is temporarily unavailable.
    }
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('College ERP'),
      actions: [
        IconButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => ProfileScreen(api: api))),
          icon: const Icon(Icons.account_circle_outlined),
          tooltip: 'Profile and security',
        ),
        IconButton(
          onPressed: _logout,
          icon: const Icon(Icons.logout),
          tooltip: 'Sign out',
        ),
      ],
    ),
    body: FutureBuilder<_DashboardData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          if (snapshot.error is ApiException &&
              (snapshot.error! as ApiException).statusCode == 401) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(snapshot.error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: _logout,
                    child: const Text('Sign in again'),
                  ),
                ],
              ),
            );
          }
          return ErrorState(
            message: snapshot.error.toString(),
            onRetry: _retryLoad,
          );
        }
        if (!snapshot.hasData) {
          return const LoadingState();
        }
        final data = snapshot.data!;
        final role = data.user['role'] as String;
        if (role == 'admin' || role == 'registrar') {
          return CollegeAdminDashboard(
            api: api,
            user: data.user,
            colleges: data.colleges,
            users: data.users,
            programs: data.programs,
            terms: data.terms,
            departments: data.departments,
            courses: data.courses,
            offerings: data.offerings,
            notices: data.notices,
            invoices: data.invoices,
            onRefresh: () async {
              setState(() => _data = _load());
              await _data;
            },
          );
        }
        if (role == 'student') {
          return CollegeStudentDashboard(
            api: api,
            user: data.user,
            programs: data.programs,
            offerings: data.offerings,
            notices: data.notices,
            schedule: data.schedule,
            grades: data.grades,
            invoices: data.invoices,
            attendance: data.attendance,
            onRefresh: () async {
              setState(() => _data = _load());
              await _data;
            },
          );
        }
        if (role == 'faculty') {
          return FacultyDashboard(
            api: api,
            user: data.user,
            offerings: data.offerings,
            onRefresh: () async {
              setState(() => _data = _load());
              await _data;
            },
          );
        }
        return RefreshIndicator(
          onRefresh: () async => setState(() => _data = _load()),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Hello, ${data.user['full_name']}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(role[0].toUpperCase() + role.substring(1)),
              const SizedBox(height: 20),
              _Metric(
                label: 'My course offerings',
                value: data.offerings.length,
              ),
              const SizedBox(height: 16),
              Text(
                'Departments',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ...data.departments.map(
                (row) => ListTile(
                  title: Text(row['name']),
                  subtitle: Text(row['code']),
                ),
              ),
              const SizedBox(height: 12),
              Text('Courses', style: Theme.of(context).textTheme.titleLarge),
              ...data.courses.map(
                (row) => ListTile(
                  title: Text(row['title']),
                  subtitle: Text('${row['code']} • ${row['credits']} credits'),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Course offerings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ...data.offerings.map(
                (row) => ListTile(
                  title: Text('${row['course_code']} · ${row['course_title']}'),
                  subtitle: Text(
                    '${row['term_name']} · Section ${row['section']} · ${row['room'] ?? 'Room TBD'}',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'College notices',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ...data.notices.map(
                (row) => ListTile(
                  title: Text(row['title']),
                  subtitle: Text(row['body']),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _DashboardData {
  const _DashboardData({
    required this.user,
    required this.departments,
    required this.courses,
    required this.offerings,
    required this.notices,
    required this.users,
    required this.programs,
    required this.schedule,
    required this.grades,
    required this.invoices,
    required this.attendance,
    required this.terms,
    required this.colleges,
  });

  final Map<String, dynamic> user;
  final List departments;
  final List courses;
  final List offerings;
  final List notices;
  final List users;
  final List programs;
  final List schedule;
  final List grades;
  final List invoices;
  final List attendance;
  final List terms;
  final List colleges;
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(label),
      trailing: Text(
        '$value',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    ),
  );
}
