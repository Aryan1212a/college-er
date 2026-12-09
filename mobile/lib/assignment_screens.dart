import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

const _assignmentTypes = [
  XTypeGroup(
    label: 'Assignment files',
    extensions: [
      'pdf',
      'txt',
      'doc',
      'docx',
      'ppt',
      'pptx',
      'zip',
      'png',
      'jpg',
      'jpeg',
    ],
  ),
];

class FacultyAssignmentsScreen extends StatefulWidget {
  const FacultyAssignmentsScreen({
    super.key,
    required this.api,
    required this.offeringId,
    required this.courseName,
  });

  final ApiClient api;
  final int offeringId;
  final String courseName;

  @override
  State<FacultyAssignmentsScreen> createState() =>
      _FacultyAssignmentsScreenState();
}

class _FacultyAssignmentsScreenState extends State<FacultyAssignmentsScreen> {
  List _assignments = [];
  bool _loading = true;
  bool _busy = false;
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
      final rows =
          await widget.api.get(
                '/api/v1/offerings/${widget.offeringId}/assignments',
              )
              as List;
      if (mounted) setState(() => _assignments = rows);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final description = TextEditingController();
    final maxScore = TextEditingController(text: '100');
    DateTime? dueOn;
    XFile? attachment;
    final details = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refreshDialog) => AlertDialog(
          title: const Text('Post assignment'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                onChanged: (_) => refreshDialog(() {}),
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              TextField(
                controller: description,
                maxLength: 10000,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Instructions'),
              ),
              TextField(
                controller: maxScore,
                onChanged: (_) => refreshDialog(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Points'),
              ),
              TextButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: dueOn ?? DateTime.now(),
                    firstDate: DateTime.now(),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) refreshDialog(() => dueOn = picked);
                },
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  dueOn == null
                      ? 'Set due date (optional)'
                      : 'Due ${dueOn!.toIso8601String().substring(0, 10)}',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  attachment = await openFile(
                    acceptedTypeGroups: _assignmentTypes,
                  );
                  refreshDialog(() {});
                },
                icon: const Icon(Icons.attach_file),
                label: Text(attachment?.name ?? 'Attach a file (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed:
                  title.text.trim().length < 2 ||
                      double.tryParse(maxScore.text) == null ||
                      (double.tryParse(maxScore.text) ?? 0) <= 0 ||
                      (double.tryParse(maxScore.text) ?? 10001) > 10000
                  ? null
                  : () => Navigator.pop(dialogContext, {
                      'title': title.text.trim(),
                      'description': description.text.trim(),
                      'max_score': maxScore.text.trim(),
                      if (dueOn != null)
                        'due_on': dueOn!.toIso8601String().substring(0, 10),
                    }),
              child: const Text('Post'),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    description.dispose();
    maxScore.dispose();
    if (details == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (attachment == null) {
        await widget.api.postForm(
          '/api/v1/offerings/${widget.offeringId}/assignments',
          fields: details,
        );
      } else {
        await widget.api.uploadFile(
          '/api/v1/offerings/${widget.offeringId}/assignments',
          filename: attachment!.name,
          bytes: await attachment!.readAsBytes(),
          fields: details,
        );
      }
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(Map assignment) async {
    try {
      final bytes = await widget.api.getBytes(
        '/api/v1/assignments/${assignment['id']}/download',
      );
      await SharePlus.instance.share(
        ShareParams(
          title: assignment['title']?.toString() ?? 'Assignment file',
          files: [
            XFile.fromData(
              bytes,
              mimeType: assignment['content_type']?.toString(),
            ),
          ],
          fileNameOverrides: [
            assignment['filename']?.toString() ?? 'assignment',
          ],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _submissions(Map assignment) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _AssignmentSubmissionsScreen(
          api: widget.api,
          assignment: assignment,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Assignments')),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.courseName,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _create,
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('Post assignment'),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) ErrorState(message: _error!),
          if (_loading)
            const LoadingState()
          else if (_assignments.isEmpty)
            const EmptyState(message: 'No assignments have been posted yet.')
          else
            ..._assignments.map((row) {
              final assignment = Map<String, dynamic>.from(row);
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.assignment_outlined),
                  title: Text(assignment['title']?.toString() ?? 'Assignment'),
                  subtitle: Text(
                    '${assignment['due_on'] == null ? 'No due date' : 'Due ${assignment['due_on']}'} · ${assignment['submission_count']} submissions${assignment['filename'] == null ? '' : '\nFile: ${assignment['filename']}'}',
                  ),
                  isThreeLine: assignment['filename'] != null,
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) => action == 'download'
                        ? _download(assignment)
                        : _submissions(assignment),
                    itemBuilder: (_) => [
                      if (assignment['filename'] != null)
                        const PopupMenuItem(
                          value: 'download',
                          child: Text('Download attachment'),
                        ),
                      const PopupMenuItem(
                        value: 'submissions',
                        child: Text('View submissions'),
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

class _AssignmentSubmissionsScreen extends StatefulWidget {
  const _AssignmentSubmissionsScreen({
    required this.api,
    required this.assignment,
  });
  final ApiClient api;
  final Map assignment;

  @override
  State<_AssignmentSubmissionsScreen> createState() =>
      _AssignmentSubmissionsScreenState();
}

class _AssignmentSubmissionsScreenState
    extends State<_AssignmentSubmissionsScreen> {
  List _rows = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows =
          await widget.api.get(
                '/api/v1/assignments/${widget.assignment['id']}/submissions',
              )
              as List;
      if (mounted) setState(() => _rows = rows);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _download(Map row) async {
    try {
      final bytes = await widget.api.getBytes(
        '/api/v1/assignment-submissions/${row['id']}/download',
      );
      await SharePlus.instance.share(
        ShareParams(
          title: row['student_name']?.toString() ?? 'Student submission',
          files: [XFile.fromData(bytes)],
          fileNameOverrides: [row['filename']?.toString() ?? 'submission'],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.assignment['title']?.toString() ?? 'Submissions'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_error != null) ErrorState(message: _error!),
        if (_rows.isEmpty)
          const EmptyState(message: 'No submissions yet.')
        else
          ..._rows.map(
            (row) => Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(row['student_name']?.toString() ?? 'Student'),
                subtitle: Text('${row['filename']} · ${row['submitted_at']}'),
                trailing: IconButton(
                  tooltip: 'Download submission',
                  onPressed: () => _download(row),
                  icon: const Icon(Icons.download_outlined),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class StudentAssignmentsScreen extends StatefulWidget {
  const StudentAssignmentsScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<StudentAssignmentsScreen> createState() =>
      _StudentAssignmentsScreenState();
}

class _StudentAssignmentsScreenState extends State<StudentAssignmentsScreen> {
  List _assignments = [];
  bool _loading = true;
  int? _busyId;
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
      final rows = await widget.api.get('/api/v1/me/assignments') as List;
      if (mounted) setState(() => _assignments = rows);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(Map assignment) async {
    try {
      final bytes = await widget.api.getBytes(
        '/api/v1/assignments/${assignment['id']}/download',
      );
      await SharePlus.instance.share(
        ShareParams(
          title: assignment['title']?.toString() ?? 'Assignment file',
          files: [
            XFile.fromData(
              bytes,
              mimeType: assignment['content_type']?.toString(),
            ),
          ],
          fileNameOverrides: [
            assignment['filename']?.toString() ?? 'assignment',
          ],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _downloadSubmission(Map submission) async {
    try {
      final bytes = await widget.api.getBytes(
        '/api/v1/assignment-submissions/${submission['id']}/download',
      );
      await SharePlus.instance.share(
        ShareParams(
          title: submission['filename']?.toString() ?? 'My submission',
          files: [XFile.fromData(bytes)],
          fileNameOverrides: [
            submission['filename']?.toString() ?? 'submission',
          ],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _submit(Map assignment) async {
    final file = await openFile(acceptedTypeGroups: _assignmentTypes);
    if (file == null || !mounted) return;
    setState(() {
      _busyId = assignment['id'] as int;
      _error = null;
    });
    try {
      await widget.api.uploadFile(
        '/api/v1/assignments/${assignment['id']}/submissions',
        filename: file.name,
        bytes: await file.readAsBytes(),
        fields: const {},
      );
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Assignments')),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null) ErrorState(message: _error!),
          if (_loading)
            const LoadingState()
          else if (_assignments.isEmpty)
            const EmptyState(message: 'No assignments are available.'),
          if (!_loading)
            ..._assignments.map((row) {
              final assignment = Map<String, dynamic>.from(row);
              final submission = assignment['submission'] as Map?;
              final expired =
                  assignment['due_on'] != null &&
                  DateUtils.dateOnly(
                    DateTime.parse(assignment['due_on']),
                  ).isBefore(DateUtils.dateOnly(DateTime.now()));
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.assignment_outlined),
                        title: Text(
                          assignment['title']?.toString() ?? 'Assignment',
                        ),
                        subtitle: Text(
                          '${assignment['course_code']} · ${assignment['course_title']} · ${assignment['term_name']}',
                        ),
                      ),
                      if (assignment['description'] != null)
                        Text(assignment['description'].toString()),
                      const SizedBox(height: 8),
                      Text(
                        '${assignment['due_on'] == null ? 'No due date' : 'Due ${assignment['due_on']}'} · ${assignment['max_score']} points',
                      ),
                      if (assignment['filename'] != null)
                        TextButton.icon(
                          onPressed: () => _download(assignment),
                          icon: const Icon(Icons.download_outlined),
                          label: Text('Download ${assignment['filename']}'),
                        ),
                      if (submission != null) ...[
                        Text(
                          'Submitted: ${submission['filename']} · ${submission['submitted_at']}',
                          style: const TextStyle(color: AppColors.teal),
                        ),
                        TextButton.icon(
                          onPressed: () => _downloadSubmission(submission),
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Download my submission'),
                        ),
                      ],
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: _busyId != null || expired
                              ? null
                              : () => _submit(assignment),
                          icon: Icon(
                            submission == null
                                ? Icons.upload_file_outlined
                                : Icons.refresh,
                          ),
                          label: Text(
                            _busyId == assignment['id']
                                ? 'Uploading…'
                                : expired
                                ? 'Deadline passed'
                                : submission == null
                                ? 'Submit file'
                                : 'Replace submission',
                          ),
                        ),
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
