import 'package:flutter/material.dart';

import 'attendance_qr_screens.dart';
import 'course_materials_screen.dart';
import 'services/api_client.dart';
import 'profile_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

class FacultyDashboard extends StatefulWidget {
  const FacultyDashboard({
    super.key,
    required this.api,
    required this.user,
    required this.offerings,
    required this.onRefresh,
  });

  final ApiClient api;
  final Map<String, dynamic> user;
  final List offerings;
  final Future<void> Function() onRefresh;

  @override
  State<FacultyDashboard> createState() => _FacultyDashboardState();
}

class _FacultyDashboardState extends State<FacultyDashboard> {
  int _selectedTab = 0;
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final courses = await Future.wait(
        widget.offerings.map((offering) async {
          final id = offering['id'];
          final data = await Future.wait([
            widget.api.get('/api/v1/offerings/$id/enrollments'),
            widget.api.get('/api/v1/offerings/$id/assessments'),
          ]);
          return {
            ...Map<String, dynamic>.from(offering),
            'student_count': (data[0] as List)
                .where((row) => row['status'] == 'enrolled')
                .length,
            'assessment_count': (data[1] as List).length,
          };
        }),
      );
      if (mounted) {
        setState(() {
          _courses = courses;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadError = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    await widget.onRefresh();
    await _loadCourses();
  }

  Future<void> _openCourse(Map<String, dynamic> course, String section) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => section == 'materials'
            ? CourseMaterialsScreen(
                api: widget.api,
                offeringId: course['id'] as int,
                courseName:
                    '${course['course_code']} · ${course['course_title']}',
                canUpload: true,
              )
            : FacultyOfferingScreen(
                api: widget.api,
                offering: course,
                section: section,
              ),
      ),
    );
    if (mounted) await _loadCourses();
  }

  Widget _moduleList(String title, String section) => RefreshIndicator(
    onRefresh: _refresh,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            _FacultyPageTitle(
              title: title,
              subtitle: 'Select a course to manage ${title.toLowerCase()}.',
              icon: section == 'attendance'
                  ? Icons.fact_check_outlined
                  : section == 'assessments'
                  ? Icons.assignment_outlined
                  : section == 'materials'
                  ? Icons.menu_book_outlined
                  : Icons.grading_outlined,
            ),
            const SizedBox(height: 20),
            if (_loading)
              const LoadingState()
            else if (_loadError != null)
              ErrorState(message: _loadError!, onRetry: _loadCourses)
            else if (_courses.isEmpty)
              const EmptyState(message: 'No offerings are assigned to you.'),
            ..._courses.map(
              (course) => _OfferingCard(
                course: course,
                onTap: () => _openCourse(course, section),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: _selectedTab == 4
        ? ProfileScreen(api: widget.api, showAppBar: false)
        : _selectedTab == 5
        ? _moduleList('Learning Materials', 'materials')
        : _selectedTab == 1
        ? _moduleList('Attendance', 'attendance')
        : _selectedTab == 2
        ? _moduleList('Assessments', 'assessments')
        : _selectedTab == 3
        ? _moduleList('Examination Marks', 'marks')
        : RefreshIndicator(
            onRefresh: _refresh,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  children: [
                    _FacultyPageTitle(
                      title:
                          'Welcome, ${widget.user['full_name'] ?? 'Faculty'}',
                      subtitle: 'Your teaching workspace',
                      icon: Icons.school_outlined,
                    ),
                    const SizedBox(height: 20),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth < 480 ? 2 : 3;
                        final cardWidth =
                            (constraints.maxWidth - (columns - 1) * 12) /
                            columns;
                        final metrics = [
                          _FacultyMetric(
                            label: 'Courses',
                            value: '${widget.offerings.length}',
                            icon: Icons.menu_book_outlined,
                            color: AppColors.primaryLight,
                          ),
                          _FacultyMetric(
                            label: 'Students',
                            value:
                                '${_courses.fold<int>(0, (sum, course) => sum + (course['student_count'] as int? ?? 0))}',
                            icon: Icons.groups_outlined,
                            color: AppColors.teal,
                          ),
                          _FacultyMetric(
                            label: 'Assessments',
                            value:
                                '${_courses.fold<int>(0, (sum, course) => sum + (course['assessment_count'] as int? ?? 0))}',
                            icon: Icons.assignment_outlined,
                            color: AppColors.warning,
                          ),
                        ];
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: metrics
                              .map(
                                (metric) =>
                                    SizedBox(width: cardWidth, child: metric),
                              )
                              .toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 28),
                    const SectionHeader('My course offerings'),
                    const SizedBox(height: 12),
                    if (_loading)
                      const LoadingState()
                    else if (_loadError != null)
                      ErrorState(message: _loadError!, onRetry: _loadCourses)
                    else if (_courses.isEmpty)
                      const EmptyState(
                        message: 'No offerings are assigned to you yet.',
                        compact: true,
                      ),
                    ..._courses.map(
                      (course) => _OfferingCard(
                        course: course,
                        onTap: () => _openCourse(course, 'all'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _selectedTab,
      onDestinationSelected: (index) => setState(() => _selectedTab = index),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.fact_check_outlined),
          label: 'Attendance',
        ),
        NavigationDestination(
          icon: Icon(Icons.assignment_outlined),
          label: 'Assessments',
        ),
        NavigationDestination(
          icon: Icon(Icons.grading_outlined),
          label: 'Exam Marks',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: 'Profile',
        ),
        NavigationDestination(
          icon: Icon(Icons.menu_book_outlined),
          label: 'Materials',
        ),
      ],
    ),
  );
}

class _FacultyMetric extends StatelessWidget {
  const _FacultyMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: color.withValues(alpha: .16),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(value, style: Theme.of(context).textTheme.titleLarge),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _FacultyPageTitle extends StatelessWidget {
  const _FacultyPageTitle({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF243B68), Color(0xFF17243B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: Colors.white.withValues(alpha: .12),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  subtitle,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _OfferingCard extends StatelessWidget {
  const _OfferingCard({required this.course, required this.onTap});
  final Map<String, dynamic> course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    margin: const EdgeInsets.only(bottom: AppSpacing.md),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: .18),
                  child: const Icon(
                    Icons.menu_book_outlined,
                    color: AppColors.primaryLight,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course['course_code']?.toString() ?? 'Course',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.primaryLight,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        course['course_title']?.toString() ?? 'Course offering',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: AppColors.muted,
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Divider(height: 1),
            ),
            Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.sm,
              children: [
                _OfferingDetail(
                  icon: Icons.calendar_today_outlined,
                  label: course['term_name']?.toString() ?? 'Term',
                ),
                _OfferingDetail(
                  icon: Icons.group_outlined,
                  label: 'Section ${course['section']}',
                ),
                _OfferingDetail(
                  icon: Icons.location_on_outlined,
                  label: course['room']?.toString() ?? 'Room TBD',
                ),
                _OfferingDetail(
                  icon: Icons.people_outline,
                  label: '${course['student_count'] ?? 0} students',
                ),
                _OfferingDetail(
                  icon: Icons.assignment_outlined,
                  label: '${course['assessment_count'] ?? 0} assessments',
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _OfferingDetail extends StatelessWidget {
  const _OfferingDetail({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: AppColors.muted),
      const SizedBox(width: AppSpacing.xs),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class FacultyOfferingScreen extends StatefulWidget {
  const FacultyOfferingScreen({
    super.key,
    required this.api,
    required this.offering,
    this.section = 'all',
  });

  final ApiClient api;
  final Map<String, dynamic> offering;
  final String section;

  @override
  State<FacultyOfferingScreen> createState() => _FacultyOfferingScreenState();
}

class _FacultyOfferingScreenState extends State<FacultyOfferingScreen> {
  List _students = [];
  List _assessments = [];
  List _sessions = [];
  DateTime _attendanceDate = DateTime.now();
  final Map<int, String?> _attendance = {};
  final Map<int, String> _savedAttendance = {};
  final Map<int, Map<int, TextEditingController>> _scores = {};
  final Map<int, Map<int, String>> _savedScores = {};
  final Map<int, Set<int>> _dirtyScores = {};
  int? _assessmentId;
  bool _loading = true;
  bool _loadingGrades = false;
  bool _gradeLoadFailed = false;
  bool _saving = false;
  String? _error;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _loadError = null;
    });
    try {
      final id = widget.offering['id'];
      final attendanceDate = _dateKey(_attendanceDate);
      final values = await Future.wait([
        widget.api.get('/api/v1/offerings/$id/enrollments'),
        widget.api.get('/api/v1/offerings/$id/assessments'),
        widget.api.get(
          '/api/v1/offerings/$id/attendance?attended_on=$attendanceDate',
        ),
        widget.api.get('/api/v1/offerings/$id/sessions'),
      ]);
      if (!mounted) return;
      _students = (values[0] as List)
          .where((row) => row['status'] == 'enrolled')
          .toList();
      _assessments = values[1] as List;
      _sessions = values[3] as List;
      final savedAttendance = {
        for (final row in values[2] as List)
          row['enrollment_id'] as int: row['status'] as String,
      };
      _assessmentId = _assessments.any((row) => row['id'] == _assessmentId)
          ? _assessmentId
          : _assessments.isEmpty
          ? null
          : _assessments.first['id'] as int;
      for (final row in _students) {
        final id = row['id'] as int;
        final previousSaved = _savedAttendance[id];
        if (!_attendance.containsKey(id) || _attendance[id] == previousSaved) {
          _attendance[id] = savedAttendance[id];
        }
      }
      final rosterIds = _students.map((row) => row['id'] as int).toSet();
      _attendance.removeWhere((id, _) => !rosterIds.contains(id));
      _savedAttendance
        ..clear()
        ..addAll(savedAttendance);
      setState(() => _loading = false);
      final assessmentId = _assessmentId;
      if (assessmentId != null) await _loadGrades(assessmentId);
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = error.toString();
        });
      }
    }
  }

  Future<void> _submitAttendance() async {
    final changedStudents = _students
        .where(
          (student) =>
              _attendance[student['id'] as int] !=
              _savedAttendance[student['id'] as int],
        )
        .toList();
    if (changedStudents.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submit attendance?'),
        content: Text(
          'Save ${changedStudents.length} attendance changes for ${_displayToday(context)}? '
          'All changes will be saved together.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Review again'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Submit attendance'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.post(
        '/api/v1/offerings/${widget.offering['id']}/attendance/batch',
        {
          'attended_on': _dateKey(_attendanceDate),
          'marks': changedStudents
              .map(
                (student) => {
                  'enrollment_id': student['id'],
                  'status': _attendance[student['id'] as int],
                },
              )
              .toList(),
        },
      );
      if (mounted) {
        setState(() {
          for (final student in _students) {
            final id = student['id'] as int;
            _savedAttendance[id] = _attendance[id]!;
          }
        });
        showSuccessSnackBar(
          context,
          'Attendance saved for ${changedStudents.length} students',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Attendance was not saved: $error');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showAttendanceQr() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FacultyAttendanceQrScreen(
          api: widget.api,
          offeringId: widget.offering['id'] as int,
          courseName:
              '${widget.offering['course_code']} · ${widget.offering['course_title']}',
          attendedOn: _dateKey(_attendanceDate),
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _createAssessment() async {
    final title = TextEditingController();
    final maxScore = TextEditingController(text: '100');
    DateTime? dueOn;
    final formKey = GlobalKey<FormState>();
    final create = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New assessment'),
        scrollable: true,
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Title'),
                maxLength: 200,
                validator: (v) => v == null || v.trim().length < 2
                    ? 'Enter at least 2 characters'
                    : null,
              ),
              TextFormField(
                controller: maxScore,
                decoration: const InputDecoration(labelText: 'Maximum score'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (v) {
                  final score = double.tryParse(v ?? '');
                  return score == null ||
                          !score.isFinite ||
                          score <= 0 ||
                          score > 10000
                      ? 'Enter a maximum from 0 to 10000'
                      : null;
                },
              ),
              StatefulBuilder(
                builder: (context, setDialogState) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Due date'),
                  subtitle: Text(
                    dueOn == null ? 'No due date' : _dateKey(dueOn!),
                  ),
                  trailing: IconButton(
                    tooltip: 'Choose due date',
                    icon: const Icon(Icons.calendar_month_outlined),
                    onPressed: () async {
                      final selected = await showDatePicker(
                        context: context,
                        initialDate: dueOn ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (selected != null) {
                        setDialogState(() => dueOn = selected);
                      }
                    },
                  ),
                ),
              ),
            ],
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
                Navigator.pop(context, {
                  'title': title.text.trim(),
                  'max_score': maxScore.text.trim(),
                  'due_on': dueOn == null ? null : _dateKey(dueOn!),
                });
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    title.dispose();
    maxScore.dispose();
    if (create == null || !mounted) return;
    await _save(() async {
      await widget.api.post(
        '/api/v1/offerings/${widget.offering['id']}/assessments',
        create,
      );
      await _load();
    }, successMessage: 'Assessment created');
  }

  Future<void> _saveGrade(int enrollmentId) async {
    final assessmentId = _assessmentId;
    if (assessmentId == null) return;
    final assessment = _assessments.firstWhere(
      (row) => row['id'] == assessmentId,
    );
    final maxScore = double.tryParse('${assessment['max_score']}');
    final score = double.tryParse(
      _scoreController(assessmentId, enrollmentId).text.trim(),
    );
    if (score == null ||
        !score.isFinite ||
        maxScore == null ||
        !maxScore.isFinite ||
        score < 0 ||
        score > maxScore) {
      setState(
        () => _error =
            'Enter a score from 0 to ${assessment['max_score']} for this assessment.',
      );
      return;
    }
    final student = _students.firstWhere((row) => row['id'] == enrollmentId);
    final savedScore = _savedScores[assessmentId]?[enrollmentId];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save grade?'),
        content: Text(
          savedScore == null
              ? 'Save $score of ${assessment['max_score']} for '
                    "${student['full_name'] ?? 'this student'}'?"
              : 'Change the saved grade from $savedScore to $score of '
                    "${assessment['max_score']} for ${student['full_name'] ?? 'this student'}?'",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Review again'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save grade'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _save(() async {
      await widget.api.post('/api/v1/assessments/$assessmentId/grades', {
        'enrollment_id': enrollmentId,
        'score': score,
      });
      _savedScores.putIfAbsent(assessmentId, () => {})[enrollmentId] = score
          .toString();
      _dirtyScores[assessmentId]?.remove(enrollmentId);
    }, successMessage: 'Grade saved');
  }

  TextEditingController _scoreController(int assessmentId, int enrollmentId) =>
      _scores
          .putIfAbsent(assessmentId, () => {})
          .putIfAbsent(enrollmentId, TextEditingController.new);

  Future<void> _loadGrades(int assessmentId) async {
    setState(() => _loadingGrades = true);
    try {
      final rows =
          await widget.api.get('/api/v1/assessments/$assessmentId/grades')
              as List;
      if (!mounted || _assessmentId != assessmentId) return;
      final saved = {
        for (final row in rows)
          row['enrollment_id'] as int: row['score'].toString(),
      };
      _savedScores[assessmentId] = saved;
      for (final student in _students) {
        final enrollmentId = student['id'] as int;
        if (!(_dirtyScores[assessmentId]?.contains(enrollmentId) ?? false)) {
          _scoreController(assessmentId, enrollmentId).text =
              saved[enrollmentId] ?? '';
        }
      }
      setState(() {
        _loadingGrades = false;
        _gradeLoadFailed = false;
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingGrades = false;
          _gradeLoadFailed = true;
          _error = 'Could not load saved grades: $error';
        });
      }
    }
  }

  String get _selectedMaxScore {
    final selected = _assessments.where((row) => row['id'] == _assessmentId);
    return selected.isEmpty ? '—' : selected.first['max_score'].toString();
  }

  Future<void> _save(
    Future<dynamic> Function() action, {
    String successMessage = 'Saved',
  }) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) {
        showSuccessSnackBar(context, successMessage);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    for (final assessmentScores in _scores.values) {
      for (final controller in assessmentScores.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${widget.offering['course_code']} · Section ${widget.offering['section']}',
      ),
    ),
    body: _loading
        ? const LoadingState()
        : _loadError != null
        ? ErrorState(message: _loadError!, onRetry: _load)
        : RefreshIndicator(
            onRefresh: _load,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 850),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  children: [
                    _FacultyPageTitle(
                      title:
                          widget.offering['course_title']?.toString() ??
                          'Course offering',
                      subtitle:
                          '${widget.offering['course_code']} · ${widget.offering['term_name']} · Section ${widget.offering['section']}',
                      icon: Icons.menu_book_outlined,
                    ),
                    const SizedBox(height: 20),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (widget.section == 'all' ||
                        widget.section == 'attendance') ...[
                      SectionHeader(
                        'Attendance · ${MaterialLocalizations.of(context).formatMediumDate(_attendanceDate)}',
                        trailing: IconButton(
                          tooltip: 'Choose attendance date',
                          icon: const Icon(Icons.calendar_month_outlined),
                          onPressed: _saving
                              ? null
                              : () async {
                                  final selected = await showDatePicker(
                                    context: context,
                                    initialDate: _attendanceDate,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2100),
                                  );
                                  if (selected != null) {
                                    if (!context.mounted) return;
                                    final hasChanges = _students.any(
                                      (student) =>
                                          _attendance[student['id'] as int] !=
                                          _savedAttendance[student['id']
                                              as int],
                                    );
                                    if (hasChanges) {
                                      final discard = await showDialog<bool>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: const Text(
                                            'Discard attendance edits?',
                                          ),
                                          content: const Text(
                                            'Unsaved attendance changes will be lost when you change the date.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, false),
                                              child: const Text('Keep editing'),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, true),
                                              child: const Text(
                                                'Discard changes',
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (discard != true || !mounted) return;
                                    }
                                    setState(() => _attendanceDate = selected);
                                    _attendance.clear();
                                    _savedAttendance.clear();
                                    await _load();
                                  }
                                },
                        ),
                      ),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'Saved marks for the selected date are loaded. Review each status; '
                            'changed marks are saved together.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_sessions.isNotEmpty) ...[
                        const SectionHeader('Class schedule'),
                        ..._sessions.map(
                          (session) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.schedule_outlined),
                            title: Text(
                              '${_weekday(session['weekday'])} · ${session['starts_at']}–${session['ends_at']}',
                            ),
                            subtitle: Text(
                              session['room'] ??
                                  widget.offering['room'] ??
                                  'Room TBD',
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      FilledButton.icon(
                        onPressed: _saving ? null : _showAttendanceQr,
                        icon: const Icon(Icons.qr_code_2),
                        label: const Text('Show student check-in QR'),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      FilledButton.icon(
                        onPressed:
                            _saving ||
                                _students.isEmpty ||
                                _students.any(
                                  (student) =>
                                      _attendance[student['id'] as int] == null,
                                ) ||
                                !_students.any(
                                  (student) =>
                                      _attendance[student['id'] as int] !=
                                      _savedAttendance[student['id'] as int],
                                )
                            ? null
                            : _submitAttendance,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(
                          _saving
                              ? 'Submitting…'
                              : 'Review and submit attendance',
                        ),
                      ),
                      if (_students.isEmpty)
                        const EmptyState(
                          message: 'No active students are enrolled.',
                          compact: true,
                        ),
                      ..._students.map((student) {
                        final id = student['id'] as int;
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  student['full_name']?.toString() ?? 'Student',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  student['student_number']?.toString() ??
                                      student['email']?.toString() ??
                                      '',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppColors.muted),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                SegmentedButton<String>(
                                  emptySelectionAllowed: true,
                                  showSelectedIcon: false,
                                  segments: const [
                                    ButtonSegment(
                                      value: 'present',
                                      icon: Icon(Icons.check_circle_outline),
                                      label: Text('Present'),
                                    ),
                                    ButtonSegment(
                                      value: 'absent',
                                      icon: Icon(Icons.cancel_outlined),
                                      label: Text('Absent'),
                                    ),
                                  ],
                                  selected:
                                      {
                                        'present',
                                        'absent',
                                      }.contains(_attendance[id])
                                      ? {_attendance[id]!}
                                      : <String>{},
                                  onSelectionChanged: _saving
                                      ? null
                                      : (selection) => setState(() {
                                          _attendance[id] = selection.first;
                                          _error = null;
                                        }),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  _attendance[id] == null
                                      ? 'Choose a status'
                                      : _attendance[id] == 'excused'
                                      ? 'Saved as excused · choose Present or Absent to change'
                                      : _attendance[id] == _savedAttendance[id]
                                      ? 'Saved for ${MaterialLocalizations.of(context).formatMediumDate(_attendanceDate)}'
                                      : 'Unsaved change',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                    if (widget.section == 'all' ||
                        widget.section == 'assessments' ||
                        widget.section == 'marks') ...[
                      const SizedBox(height: 24),
                      SectionHeader(
                        widget.section == 'marks'
                            ? 'Examination marks'
                            : 'Assessments',
                        trailing: IconButton(
                          tooltip: 'Create assessment',
                          onPressed: _saving || widget.section == 'marks'
                              ? null
                              : _createAssessment,
                          icon: const Icon(Icons.add),
                        ),
                      ),
                      if (widget.section == 'assessments') ...[
                        if (_assessments.isEmpty)
                          const EmptyState(
                            message: 'No assessments yet. Use + to create one.',
                            compact: true,
                          ),
                        ..._assessments.map(
                          (assessment) => Card(
                            margin: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppColors.warning
                                        .withValues(alpha: .16),
                                    child: const Icon(
                                      Icons.assignment_outlined,
                                      color: AppColors.warning,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          assessment['title']?.toString() ??
                                              'Assessment',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          assessment['due_on'] == null
                                              ? 'No due date'
                                              : 'Due ${assessment['due_on']}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: AppColors.muted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Chip(
                                    label: Text(
                                      'Max ${assessment['max_score']}',
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (widget.section != 'assessments') ...[
                        if (_assessments.isEmpty)
                          const EmptyState(
                            message:
                                'Create an assessment before entering grades.',
                            compact: true,
                          )
                        else ...[
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              child: Text(
                                'Saved grades load for the selected assessment. '
                                'Blank fields are not submitted; review edits before saving.',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: AppColors.muted),
                              ),
                            ),
                          ),
                          DropdownButtonFormField<int>(
                            initialValue: _assessmentId,
                            decoration: const InputDecoration(
                              labelText: 'Assessment',
                            ),
                            items: _assessments
                                .map(
                                  (row) => DropdownMenuItem<int>(
                                    value: row['id'] as int,
                                    child: Text(
                                      '${row['title']} · max ${row['max_score']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: _saving
                                ? null
                                : (value) async {
                                    if (value == null) return;
                                    setState(() {
                                      _assessmentId = value;
                                      _error = null;
                                    });
                                    await _loadGrades(value);
                                  },
                          ),
                          if (_loadingGrades)
                            const Padding(
                              padding: EdgeInsets.all(AppSpacing.md),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          ..._students.map((student) {
                            final id = student['id'] as int;
                            final assessmentId = _assessmentId;
                            if (assessmentId == null) {
                              return const SizedBox.shrink();
                            }
                            final controller = _scoreController(
                              assessmentId,
                              id,
                            );
                            final savedScore = _savedScores[assessmentId]?[id];
                            final isDirty =
                                _dirtyScores[assessmentId]?.contains(id) ??
                                false;
                            final stateLabel = isDirty
                                ? 'Unsaved edit · saved score ${savedScore ?? 'none'}'
                                : savedScore == null
                                ? 'No saved grade'
                                : 'Saved score $savedScore';
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      student['full_name']?.toString() ??
                                          'Student',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: controller,
                                            enabled: !_saving,
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Score · max $_selectedMaxScore',
                                            ),
                                            onChanged: (_) => setState(() {
                                              _dirtyScores
                                                  .putIfAbsent(
                                                    assessmentId,
                                                    () => {},
                                                  )
                                                  .add(id);
                                              _error = null;
                                            }),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        IconButton.filledTonal(
                                          tooltip: 'Save grade',
                                          onPressed:
                                              _saving ||
                                                  _loadingGrades ||
                                                  _gradeLoadFailed ||
                                                  !isDirty
                                              ? null
                                              : () => _saveGrade(id),
                                          icon: const Icon(Icons.save_outlined),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Text(
                                      stateLabel,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: AppColors.muted),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
  );
}

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String _weekday(dynamic value) => switch (value) {
  1 => 'Monday',
  2 => 'Tuesday',
  3 => 'Wednesday',
  4 => 'Thursday',
  5 => 'Friday',
  6 => 'Saturday',
  7 => 'Sunday',
  _ => 'Class',
};

String _displayToday(BuildContext context) =>
    MaterialLocalizations.of(context).formatMediumDate(DateTime.now());
