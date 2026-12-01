import 'package:flutter/material.dart';

import 'services/api_client.dart';
import 'widgets/app_components.dart';

class AdminFacultyAssignmentsScreen extends StatefulWidget {
  const AdminFacultyAssignmentsScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<AdminFacultyAssignmentsScreen> createState() =>
      _AdminFacultyAssignmentsScreenState();
}

class _AdminFacultyAssignmentsScreenState
    extends State<AdminFacultyAssignmentsScreen> {
  List _offerings = [];
  List _users = [];
  final Map<int, int?> _selectedFaculty = {};
  final Map<int, int?> _savedFaculty = {};
  bool _loading = true;
  int? _savingOfferingId;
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
        widget.api.get('/api/v1/offerings'),
        widget.api.get('/api/v1/users'),
      ]);
      if (!mounted) return;
      final offerings = result[0] as List;
      setState(() {
        _offerings = offerings;
        _users = result[1] as List;
        _savedFaculty
          ..clear()
          ..addAll({
            for (final row in offerings)
              row['id'] as int: row['faculty_id'] as int?,
          });
        _selectedFaculty
          ..clear()
          ..addAll(_savedFaculty);
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString();
        });
      }
    }
  }

  List get _faculty =>
      _users.where((user) => user['role'] == 'faculty').toList();

  Future<void> _save(int offeringId) async {
    setState(() {
      _savingOfferingId = offeringId;
      _error = null;
    });
    try {
      await widget.api.patch('/api/v1/offerings/$offeringId/faculty', {
        'faculty_id': _selectedFaculty[offeringId],
      });
      if (!mounted) return;
      setState(() => _savedFaculty[offeringId] = _selectedFaculty[offeringId]);
      showSuccessSnackBar(context, 'Faculty assignment updated');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _savingOfferingId = null);
    }
  }

  String _facultyName(int? id) {
    if (id == null) return 'Unassigned';
    final match = _users.where((user) => user['id'] == id);
    return match.isEmpty
        ? 'Faculty member'
        : match.first['full_name'].toString();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Faculty Course Assignments')),
    body: _loading
        ? const LoadingState()
        : _error != null && _offerings.isEmpty
        ? ErrorState(message: _error!, onRetry: _load)
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                const PageHeader(
                  title: 'Assign faculty to course offerings',
                  subtitle:
                      'Choose an active faculty member for each course section.',
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (_offerings.isEmpty)
                  const EmptyState(message: 'Create a course offering first.')
                else
                  ..._offerings.map((row) {
                    final id = row['id'] as int;
                    final assignedId = _selectedFaculty[id];
                    final choices = _faculty
                        .where(
                          (faculty) =>
                              faculty['active'] == true ||
                              faculty['id'] == assignedId,
                        )
                        .toList();
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${row['course_code']} · ${row['course_title']}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${row['term_name']} · Section ${row['section']}',
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<int?>(
                              initialValue: assignedId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText:
                                    'Faculty · ${_facultyName(assignedId)}',
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('Unassigned'),
                                ),
                                ...choices.map(
                                  (faculty) => DropdownMenuItem<int?>(
                                    value: faculty['id'] as int,
                                    child: Text(
                                      '${faculty['full_name']}${faculty['active'] == true ? '' : ' · inactive'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: _savingOfferingId != null
                                  ? null
                                  : (value) => setState(
                                      () => _selectedFaculty[id] = value,
                                    ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed:
                                  _savingOfferingId != null ||
                                      _selectedFaculty[id] == _savedFaculty[id]
                                  ? null
                                  : () => _save(id),
                              icon: _savingOfferingId == id
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.save_outlined),
                              label: const Text('Save assignment'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
  );
}
