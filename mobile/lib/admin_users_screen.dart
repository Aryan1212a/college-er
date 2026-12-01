import 'package:flutter/material.dart';

import 'services/api_client.dart';
import 'widgets/app_components.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List _users = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _role = 'all';
  int? _busyUserId;
  int? _currentUserId;
  String? _currentUserRole;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await Future.wait([
        widget.api.get('/api/v1/users'),
        widget.api.get('/api/v1/auth/me'),
      ]);
      final users = result[0] as List;
      if (!mounted) return;
      setState(() {
        _users = users;
        _currentUserId = result[1]['id'] as int;
        _currentUserRole = result[1]['role'] as String?;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  List get _visibleUsers => _users.where((user) {
    final matchesRole = _role == 'all' || user['role'] == _role;
    final search = _query.trim().toLowerCase();
    final matchesSearch =
        search.isEmpty ||
        [
          'full_name',
          'email',
          'student_number',
          'erp_id',
          'admission_number',
          'roll_number',
        ].any(
          (field) =>
              user[field]?.toString().toLowerCase().contains(search) ?? false,
        );
    return matchesRole && matchesSearch;
  }).toList();

  Future<void> _openEditor([Map<String, dynamic>? user]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UserEditor(api: widget.api, user: user),
    );
    if (saved == true) await _load();
  }

  Future<void> _setActive(Map<String, dynamic> user) async {
    final id = user['id'] as int;
    final active = user['active'] != true;
    setState(() => _busyUserId = id);
    try {
      await widget.api.patch('/api/v1/users/$id', {'active': active});
      await _load();
      if (mounted) {
        showSuccessSnackBar(
          context,
          active ? 'User activated' : 'User deactivated',
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  Future<void> _resetPassword(Map<String, dynamic> user) async {
    final password = TextEditingController();
    final confirm = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final newPassword = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Reset password for ${user['full_name']}?'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Set a temporary password and share it with the user securely.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New temporary password',
                  ),
                  validator: (value) => value == null || value.length < 8
                      ? 'Use at least 8 characters'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: confirm,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                  ),
                  validator: (value) =>
                      value != password.text ? 'Passwords do not match' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context, password.text);
              }
            },
            child: const Text('Reset password'),
          ),
        ],
      ),
    );
    password.dispose();
    confirm.dispose();
    if (newPassword == null || !mounted) return;

    final id = user['id'] as int;
    setState(() => _busyUserId = id);
    try {
      await widget.api.post('/api/v1/users/$id/password', {
        'new_password': newPassword,
      });
      if (mounted) {
        showSuccessSnackBar(
          context,
          'Password reset. Share it with the user securely.',
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('User Management')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _openEditor(),
      icon: const Icon(Icons.add),
      label: const Text('Add User'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final search = TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search name, email, or student identifiers',
                ),
              );
              final role = DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All roles')),
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(
                    value: 'registrar',
                    child: Text('Registrar'),
                  ),
                  DropdownMenuItem(value: 'faculty', child: Text('Faculty')),
                  DropdownMenuItem(value: 'student', child: Text('Student')),
                ],
                onChanged: (value) => setState(() => _role = value ?? 'all'),
              );
              return constraints.maxWidth < 560
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [search, const SizedBox(height: 12), role],
                    )
                  : Row(
                      children: [
                        Expanded(flex: 3, child: search),
                        const SizedBox(width: 16),
                        Expanded(flex: 2, child: role),
                      ],
                    );
            },
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _visibleUsers.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 100),
                            Center(child: Text('No users match this search.')),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                          itemCount: _visibleUsers.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final user =
                                _visibleUsers[index] as Map<String, dynamic>;
                            final active = user['active'] == true;
                            final id = user['id'] as int;
                            return Card(
                              margin: EdgeInsets.zero,
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(
                                    0xFF2563EB,
                                  ).withValues(alpha: 0.18),
                                  child: Icon(
                                    user['role'] == 'faculty'
                                        ? Icons.school_outlined
                                        : Icons.person_outline_rounded,
                                    color: const Color(0xFF60A5FA),
                                  ),
                                ),
                                title: Text(user['full_name'] as String),
                                subtitle: Text(
                                  [
                                    user['email'],
                                    user['role'],
                                    if (user['student_number'] != null)
                                      user['student_number'],
                                    if (user['erp_id'] != null)
                                      'ERP ${user['erp_id']}',
                                    if (user['admission_number'] != null)
                                      'Adm. ${user['admission_number']}',
                                    if (user['roll_number'] != null)
                                      'Roll ${user['roll_number']}',
                                    active ? 'Active' : 'Inactive',
                                  ].join(' · '),
                                ),
                                trailing: _busyUserId == id
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : PopupMenuButton<String>(
                                        tooltip: 'User actions',
                                        onSelected: (action) {
                                          if (action == 'edit') {
                                            _openEditor(user);
                                          } else if (action == 'password') {
                                            _resetPassword(user);
                                          } else {
                                            _setActive(user);
                                          }
                                        },
                                        itemBuilder: (_) => [
                                          const PopupMenuItem(
                                            value: 'edit',
                                            child: ListTile(
                                              contentPadding: EdgeInsets.zero,
                                              leading: Icon(
                                                Icons.edit_outlined,
                                              ),
                                              title: Text('Edit details'),
                                            ),
                                          ),
                                          if (_currentUserRole == 'admin' &&
                                              id != _currentUserId)
                                            const PopupMenuItem(
                                              value: 'password',
                                              child: ListTile(
                                                contentPadding: EdgeInsets.zero,
                                                leading: Icon(
                                                  Icons.lock_reset_outlined,
                                                ),
                                                title: Text('Reset password'),
                                              ),
                                            ),
                                          PopupMenuItem(
                                            value: 'active',
                                            child: ListTile(
                                              contentPadding: EdgeInsets.zero,
                                              leading: Icon(
                                                active
                                                    ? Icons.person_off_outlined
                                                    : Icons
                                                          .person_outline_rounded,
                                              ),
                                              title: Text(
                                                active
                                                    ? 'Deactivate'
                                                    : 'Activate',
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            );
                          },
                        ),
                ),
        ),
      ],
    ),
  );
}

class _UserEditor extends StatefulWidget {
  const _UserEditor({required this.api, this.user});

  final ApiClient api;
  final Map<String, dynamic>? user;

  @override
  State<_UserEditor> createState() => _UserEditorState();
}

class _UserEditorState extends State<_UserEditor> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.user?['full_name'] as String?,
  );
  late final _email = TextEditingController(
    text: widget.user?['email'] as String?,
  );
  late final _studentNumber = TextEditingController(
    text: widget.user?['student_number'] as String?,
  );
  late final _erpId = TextEditingController(
    text: widget.user?['erp_id'] as String?,
  );
  late final _admissionNumber = TextEditingController(
    text: widget.user?['admission_number'] as String?,
  );
  late final _rollNumber = TextEditingController(
    text: widget.user?['roll_number'] as String?,
  );
  final _password = TextEditingController();
  List _departments = [];
  List _programs = [];
  List _courses = [];
  List _offerings = [];
  Set<int> _existingProgramIds = {};
  Set<int> _existingOfferingIds = {};
  final Set<int> _selectedOfferingIds = {};
  int? _departmentId;
  int? _programId;
  int? _offeringToAdd;
  int? _savedUserId;
  bool _loadingAcademicOptions = false;
  String? _academicError;
  String _role = 'student';
  bool _busy = false;
  String? _error;

  bool get _isNew => widget.user == null;
  bool get _isStudent =>
      _isNew ? _role == 'student' : widget.user?['role'] == 'student';

  @override
  void initState() {
    super.initState();
    if (_isStudent) _loadAcademicOptions();
  }

  Future<void> _loadAcademicOptions() async {
    setState(() {
      _loadingAcademicOptions = true;
      _academicError = null;
    });
    try {
      final requests = <Future<dynamic>>[
        widget.api.get('/api/v1/departments'),
        widget.api.get('/api/v1/programs'),
        widget.api.get('/api/v1/courses'),
        widget.api.get('/api/v1/offerings'),
      ];
      if (widget.user != null) {
        requests.addAll([
          widget.api.get('/api/v1/program-enrollments'),
          widget.api.get('/api/v1/enrollments'),
        ]);
      }
      final result = await Future.wait(requests);
      if (!mounted) return;
      final departments = result[0] as List;
      final programs = result[1] as List;
      final courses = result[2] as List;
      final offerings = result[3] as List;
      final programEnrollments = widget.user == null
          ? const []
          : (result[4] as List)
                .where((row) => row['student_id'] == widget.user!['id'])
                .toList();
      final courseEnrollments = widget.user == null
          ? const []
          : (result[5] as List)
                .where((row) => row['student_id'] == widget.user!['id'])
                .toList();
      final existingPrograms = programEnrollments
          .map<int>((row) => row['program_id'] as int)
          .toSet();
      final existingOfferings = courseEnrollments
          .map<int>((row) => row['offering_id'] as int)
          .toSet();
      final currentProgram = programs.cast<Map<String, dynamic>?>().firstWhere(
        (program) => existingPrograms.contains(program?['id']),
        orElse: () => null,
      );
      setState(() {
        _departments = departments;
        _programs = programs;
        _courses = courses;
        _offerings = offerings;
        _existingProgramIds = existingPrograms;
        _existingOfferingIds = existingOfferings;
        _selectedOfferingIds.addAll(existingOfferings);
        _programId = currentProgram?['id'] as int?;
        _departmentId =
            currentProgram?['department_id'] as int? ??
            (departments.isEmpty ? null : departments.first['id'] as int);
        _programId =
            _programsForDepartment.any((program) => program['id'] == _programId)
            ? _programId
            : null;
        _loadingAcademicOptions = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingAcademicOptions = false;
        _academicError = error.toString();
      });
    }
  }

  List get _programsForDepartment => _programs
      .where((program) => program['department_id'] == _departmentId)
      .toList();

  List get _offeringsForDepartment {
    final courseIds = _courses
        .where((course) => course['department_id'] == _departmentId)
        .map((course) => course['id'])
        .toSet();
    return _offerings
        .where((offering) => courseIds.contains(offering['course_id']))
        .toList();
  }

  Map<String, dynamic>? _courseForOffering(int offeringId) {
    final offering = _offerings.cast<Map<String, dynamic>?>().firstWhere(
      (item) => item?['id'] == offeringId,
      orElse: () => null,
    );
    if (offering == null) return null;
    return _courses.cast<Map<String, dynamic>?>().firstWhere(
      (course) => course?['id'] == offering['course_id'],
      orElse: () => null,
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = <String, dynamic>{
      'full_name': _name.text.trim(),
      'email': _email.text.trim(),
      if (_isStudent) 'student_number': _studentNumber.text.trim(),
      if (_isStudent)
        'erp_id': _erpId.text.trim().isEmpty ? null : _erpId.text.trim(),
      if (_isStudent)
        'admission_number': _admissionNumber.text.trim().isEmpty
            ? null
            : _admissionNumber.text.trim(),
      if (_isStudent)
        'roll_number': _rollNumber.text.trim().isEmpty
            ? null
            : _rollNumber.text.trim(),
      if (_isNew) ...{
        'role': _role,
        'password': _password.text,
        if (!_isStudent) 'student_number': null,
      },
    };
    try {
      if (_isNew && _savedUserId == null) {
        final saved = await widget.api.post('/api/v1/users', body);
        _savedUserId = saved['id'] as int;
      } else if (_isNew) {
        await widget.api.patch('/api/v1/users/$_savedUserId', {
          'full_name': _name.text.trim(),
          'email': _email.text.trim(),
          'student_number': _studentNumber.text.trim(),
          'erp_id': _erpId.text.trim().isEmpty ? null : _erpId.text.trim(),
          'admission_number': _admissionNumber.text.trim().isEmpty
              ? null
              : _admissionNumber.text.trim(),
          'roll_number': _rollNumber.text.trim().isEmpty
              ? null
              : _rollNumber.text.trim(),
        });
      } else {
        await widget.api.patch('/api/v1/users/${widget.user!['id']}', body);
      }
      if (_isStudent) await _saveAcademicAssignments();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveAcademicAssignments() async {
    final studentId = _savedUserId ?? widget.user!['id'] as int;
    if (_programId != null && !_existingProgramIds.contains(_programId)) {
      await widget.api.post('/api/v1/program-enrollments', {
        'student_id': studentId,
        'program_id': _programId,
        'started_on': DateTime.now().toIso8601String().substring(0, 10),
      });
      _existingProgramIds.add(_programId!);
    }
    for (final offeringId in _selectedOfferingIds.difference(
      _existingOfferingIds,
    )) {
      await widget.api.post('/api/v1/enrollments', {
        'student_id': studentId,
        'offering_id': offeringId,
      });
      _existingOfferingIds.add(offeringId);
    }
  }

  void _addOffering() {
    if (_offeringToAdd != null) {
      setState(() => _selectedOfferingIds.add(_offeringToAdd!));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _studentNumber.dispose();
    _erpId.dispose();
    _admissionNumber.dispose();
    _rollNumber.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_isNew ? 'Add college user' : 'Edit user'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (value) => value == null || value.trim().length < 2
                    ? 'Enter a name'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (value) => value == null || !value.contains('@')
                    ? 'Enter a valid email'
                    : null,
              ),
              if (_isNew)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: DropdownButtonFormField<String>(
                    initialValue: _role,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: const [
                      DropdownMenuItem(
                        value: 'student',
                        child: Text('Student'),
                      ),
                      DropdownMenuItem(
                        value: 'faculty',
                        child: Text('Faculty'),
                      ),
                      DropdownMenuItem(
                        value: 'registrar',
                        child: Text('Registrar'),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => _role = value ?? 'student'),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Role'),
                    child: Text(widget.user!['role'] as String),
                  ),
                ),
              if (_isStudent)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextFormField(
                    controller: _studentNumber,
                    decoration: const InputDecoration(
                      labelText: 'Student number',
                    ),
                    validator: (value) =>
                        _isStudent && (value == null || value.trim().isEmpty)
                        ? 'Student number is required'
                        : null,
                  ),
                ),
              if (_isStudent)
                for (final entry in [
                  ('ERP ID', _erpId),
                  ('Admission No.', _admissionNumber),
                  ('Roll No.', _rollNumber),
                ])
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextFormField(
                      controller: entry.$2,
                      maxLength: 40,
                      decoration: InputDecoration(
                        labelText: entry.$1,
                        counterText: '',
                      ),
                    ),
                  ),
              if (_isStudent) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Academic assignment',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (_loadingAcademicOptions)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  )
                else if (_academicError != null)
                  TextButton.icon(
                    onPressed: _loadAcademicOptions,
                    icon: const Icon(Icons.refresh),
                    label: Text('Could not load programs and courses. Retry'),
                  )
                else ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: _departmentId,
                    decoration: const InputDecoration(labelText: 'Department'),
                    items: _departments
                        .map(
                          (department) => DropdownMenuItem<int>(
                            value: department['id'] as int,
                            child: Text(
                              '${department['code']} · ${department['name']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (value) => setState(() {
                            _departmentId = value;
                            _programId = null;
                            _offeringToAdd = null;
                          }),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: _programId,
                    decoration: const InputDecoration(
                      labelText: 'Degree program',
                    ),
                    items: _programsForDepartment
                        .map(
                          (program) => DropdownMenuItem<int>(
                            value: program['id'] as int,
                            child: Text(
                              '${program['code']} · ${program['name']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _programId = value),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          initialValue:
                              _offeringsForDepartment.any(
                                (item) => item['id'] == _offeringToAdd,
                              )
                              ? _offeringToAdd
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Course offering',
                          ),
                          items: _offeringsForDepartment.map((offering) {
                            final course = _courseForOffering(
                              offering['id'] as int,
                            );
                            return DropdownMenuItem<int>(
                              value: offering['id'] as int,
                              child: Text(
                                '${course?['code'] ?? ''} · ${course?['title'] ?? ''} · ${offering['term_name']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: _busy
                              ? null
                              : (value) =>
                                    setState(() => _offeringToAdd = value),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Add course offering',
                        onPressed:
                            _busy ||
                                _offeringToAdd == null ||
                                _selectedOfferingIds.contains(_offeringToAdd)
                            ? null
                            : _addOffering,
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                  if (_selectedOfferingIds.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      children: _selectedOfferingIds.map((id) {
                        final course = _courseForOffering(id);
                        final isExisting = _existingOfferingIds.contains(id);
                        return InputChip(
                          label: Text(
                            '${course?['code'] ?? 'Course'}${isExisting ? ' · enrolled' : ''}',
                          ),
                          onDeleted: _busy || isExisting
                              ? null
                              : () => setState(
                                  () => _selectedOfferingIds.remove(id),
                                ),
                        );
                      }).toList(),
                    ),
                  if (_departments.isEmpty ||
                      _programsForDepartment.isEmpty ||
                      _offeringsForDepartment.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Add a department, degree program, and course offering to assign them here.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ],
              if (_isNew)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Temporary password',
                      helperText: 'At least 8 characters',
                    ),
                    validator: (value) => value == null || value.length < 8
                        ? 'Use at least 8 characters'
                        : null,
                  ),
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
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'Saving…' : 'Save'),
      ),
    ],
  );
}
