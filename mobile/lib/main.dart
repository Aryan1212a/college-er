import 'package:flutter/material.dart';

import 'services/api_client.dart';

final api = ApiClient();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CollegeErpApp());
}

class CollegeErpApp extends StatelessWidget {
  const CollegeErpApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'College ERP',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF174C78)),
      useMaterial3: true,
    ),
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
      api.token = result['access_token'] as String;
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
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'College ERP',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text('Sign in to your college account.'),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _collegeCode,
                    decoration: const InputDecoration(
                      labelText: 'College code',
                    ),
                    validator: _required,
                  ),
                  TextFormField(
                    controller: _email,
                    decoration: const InputDecoration(labelText: 'Email'),
                    keyboardType: TextInputType.emailAddress,
                    validator: _required,
                  ),
                  TextFormField(
                    controller: _password,
                    decoration: const InputDecoration(labelText: 'Password'),
                    obscureText: true,
                    validator: _required,
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _busy ? null : _login,
                    child: Text(_busy ? 'Signing in…' : 'Sign in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
    final isStudent = user['role'] == 'student';
    final results = await Future.wait([
      api.get('/api/v1/departments'),
      api.get('/api/v1/courses'),
      api.get('/api/v1/offerings'),
      api.get('/api/v1/notices'),
      isStudent ? api.get('/api/v1/me/programs') : Future.value([]),
      isStudent ? api.get('/api/v1/me/schedule') : Future.value([]),
      isStudent ? api.get('/api/v1/me/grades') : Future.value([]),
      isStudent ? api.get('/api/v1/me/invoices') : Future.value([]),
      isStudent ? api.get('/api/v1/me/attendance') : Future.value([]),
    ]);
    return _DashboardData(
      user,
      results[0] as List,
      results[1] as List,
      results[2] as List,
      results[3] as List,
      results[4] as List,
      results[5] as List,
      results[6] as List,
      results[7] as List,
      results[8] as List,
    );
  }

  void _logout() {
    api.token = null;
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
          return Center(child: Text(snapshot.error.toString()));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data!;
        final role = data.user['role'] as String;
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
              if (role == 'admin' || role == 'registrar') ...[
                _Metric(label: 'Departments', value: data.departments.length),
                _Metric(label: 'Courses', value: data.courses.length),
                _Metric(
                  label: 'Course offerings',
                  value: data.offerings.length,
                ),
              ] else ...[
                _Metric(
                  label: 'My course offerings',
                  value: data.offerings.length,
                ),
              ],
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
              if (role == 'student') ...[
                const SizedBox(height: 12),
                Text(
                  'Degree programs',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ...data.programs.map(
                  (row) => ListTile(
                    title: Text(row['name']),
                    subtitle: Text('${row['code']} · ${row['status']}'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'My schedule',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ...data.schedule.map(
                  (row) => ListTile(
                    title: Text(
                      '${row['course_code']} · ${row['course_title']}',
                    ),
                    subtitle: Text(
                      'Day ${row['weekday']} · ${row['starts_at']}–${row['ends_at']} · ${row['room'] ?? 'Room TBD'}',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Grades · ${data.grades.length}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text('Attendance records · ${data.attendance.length}'),
                const SizedBox(height: 12),
                Text(
                  'Fee invoices',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ...data.invoices.map(
                  (row) => ListTile(
                    title: Text(row['description']),
                    subtitle: Text(
                      '${row['amount']} · ${row['status']} · due ${row['due_on']}',
                    ),
                  ),
                ),
              ],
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
  const _DashboardData(
    this.user,
    this.departments,
    this.courses,
    this.offerings,
    this.notices,
    this.programs,
    this.schedule,
    this.grades,
    this.invoices,
    this.attendance,
  );
  final Map<String, dynamic> user;
  final List departments;
  final List courses;
  final List offerings;
  final List notices;
  final List programs;
  final List schedule;
  final List grades;
  final List invoices;
  final List attendance;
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
