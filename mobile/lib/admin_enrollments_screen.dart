import 'package:flutter/material.dart';

import 'services/api_client.dart';
import 'widgets/app_components.dart';

class AdminEnrollmentsScreen extends StatefulWidget {
  const AdminEnrollmentsScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<AdminEnrollmentsScreen> createState() => _AdminEnrollmentsScreenState();
}

class _AdminEnrollmentsScreenState extends State<AdminEnrollmentsScreen> {
  List _students = [];
  List _programs = [];
  List _offerings = [];
  List _programEnrollments = [];
  List _courseEnrollments = [];
  int? _studentId;
  int? _programId;
  int? _offeringId;
  DateTime _startedOn = DateTime.now();
  bool _loading = true;
  bool _saving = false;
  String? _error;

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
        widget.api.get('/api/v1/programs'),
        widget.api.get('/api/v1/offerings'),
        widget.api.get('/api/v1/program-enrollments'),
        widget.api.get('/api/v1/enrollments'),
      ]);
      if (!mounted) return;
      setState(() {
        _students = (result[0] as List)
            .where(
              (user) => user['role'] == 'student' && user['active'] == true,
            )
            .toList();
        _programs = result[1] as List;
        _offerings = result[2] as List;
        _programEnrollments = result[3] as List;
        _courseEnrollments = result[4] as List;
        _loading = false;
        _studentId = _validSelection(_studentId, _students);
        _programId = _validSelection(_programId, _programs);
        _offeringId = _validSelection(_offeringId, _offerings);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  int? _validSelection(int? selected, List options) =>
      options.any((item) => item['id'] == selected)
      ? selected
      : options.isEmpty
      ? null
      : options.first['id'] as int;

  bool get _programAlreadyAssigned => _programEnrollments.any(
    (row) => row['student_id'] == _studentId && row['program_id'] == _programId,
  );

  bool get _courseAlreadyEnrolled => _courseEnrollments.any(
    (row) =>
        row['student_id'] == _studentId && row['offering_id'] == _offeringId,
  );

  Future<void> _assignProgram() async {
    if (_studentId == null || _programId == null) return;
    await _save('/api/v1/program-enrollments', {
      'student_id': _studentId,
      'program_id': _programId,
      'started_on': _date(_startedOn),
    }, 'Student assigned to program');
  }

  Future<void> _enrollCourse() async {
    if (_studentId == null || _offeringId == null) return;
    await _save('/api/v1/enrollments', {
      'student_id': _studentId,
      'offering_id': _offeringId,
    }, 'Student enrolled in course offering');
  }

  Future<void> _save(
    String path,
    Map<String, dynamic> body,
    String message,
  ) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.post(path, body);
      await _load();
      if (mounted) {
        showSuccessSnackBar(context, message);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Student Enrollments')),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null && _students.isEmpty
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                _formCard(
                  title: 'Assign Degree Program',
                  child: Column(
                    children: [
                      _studentPicker(),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _programId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Program'),
                        items: _programs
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
                        onChanged: _saving
                            ? null
                            : (value) => setState(() => _programId = value),
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Program start date'),
                        subtitle: Text(_date(_startedOn)),
                        trailing: IconButton(
                          tooltip: 'Choose start date',
                          icon: const Icon(Icons.calendar_month_outlined),
                          onPressed: _saving ? null : _pickStartDate,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed:
                            _saving ||
                                _studentId == null ||
                                _programId == null ||
                                _programAlreadyAssigned
                            ? null
                            : _assignProgram,
                        icon: const Icon(Icons.add_circle_outline),
                        label: Text(
                          _programAlreadyAssigned
                              ? 'Program already assigned'
                              : 'Assign program',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _formCard(
                  title: 'Enroll in Course Offering',
                  child: Column(
                    children: [
                      _studentPicker(),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _offeringId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Course offering',
                        ),
                        items: _offerings
                            .map(
                              (offering) => DropdownMenuItem<int>(
                                value: offering['id'] as int,
                                child: Text(
                                  '${offering['course_code']} · ${offering['term_name']} · ${offering['section']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _saving
                            ? null
                            : (value) => setState(() => _offeringId = value),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed:
                            _saving ||
                                _studentId == null ||
                                _offeringId == null ||
                                _courseAlreadyEnrolled
                            ? null
                            : _enrollCourse,
                        icon: const Icon(Icons.how_to_reg_outlined),
                        label: Text(
                          _courseAlreadyEnrolled
                              ? 'Already enrolled'
                              : 'Enroll student',
                        ),
                      ),
                    ],
                  ),
                ),
                if (_students.isEmpty ||
                    _programs.isEmpty ||
                    _offerings.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'To enroll students, add at least one active student, program, and course offering.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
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
                const SizedBox(height: 24),
                Text(
                  'Program Assignments',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (_programEnrollments.isEmpty)
                  const _EmptyEnrollment('No program assignments yet.')
                else
                  ..._programEnrollments.map(
                    (row) => _assignmentTile(
                      studentId: row['student_id'] as int,
                      title: _nameOf(_programs, row['program_id']) ?? 'Program',
                      detail: '${row['started_on']} · ${row['status']}',
                      icon: Icons.school_outlined,
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  'Course Enrollments',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (_courseEnrollments.isEmpty)
                  const _EmptyEnrollment('No course enrollments yet.')
                else
                  ..._courseEnrollments.map((row) {
                    final offering = _find(_offerings, row['offering_id']);
                    return _assignmentTile(
                      studentId: row['student_id'] as int,
                      title: offering == null
                          ? 'Course offering'
                          : '${offering['course_code']} · ${offering['course_title']}',
                      detail:
                          '${offering?['term_name'] ?? ''} · Section ${offering?['section'] ?? ''} · ${row['status']}',
                      icon: Icons.menu_book_outlined,
                    );
                  }),
              ],
            ),
          ),
  );

  Widget _studentPicker() => DropdownButtonFormField<int>(
    initialValue: _studentId,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Student'),
    items: _students
        .map(
          (student) => DropdownMenuItem<int>(
            value: student['id'] as int,
            child: Text(
              '${student['full_name']} · ${student['student_number'] ?? student['email']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList(),
    onChanged: _saving ? null : (value) => setState(() => _studentId = value),
  );

  Widget _formCard({required String title, required Widget child}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );

  Widget _assignmentTile({
    required int studentId,
    required String title,
    required String detail,
    required IconData icon,
  }) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text('${_nameOf(_students, studentId) ?? 'Student'} · $detail'),
    ),
  );

  Map<String, dynamic>? _find(List items, dynamic id) {
    for (final item in items) {
      if (item['id'] == id) return Map<String, dynamic>.from(item);
    }
    return null;
  }

  String? _nameOf(List items, dynamic id) {
    final item = _find(items, id);
    return item?['name']?.toString() ?? item?['full_name']?.toString();
  }

  Future<void> _pickStartDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _startedOn,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null && mounted) setState(() => _startedOn = selected);
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

class _EmptyEnrollment extends StatelessWidget {
  const _EmptyEnrollment(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(message, style: Theme.of(context).textTheme.bodySmall),
  );
}
