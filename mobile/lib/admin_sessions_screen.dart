import 'package:flutter/material.dart';

import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

class AdminSessionsScreen extends StatefulWidget {
  const AdminSessionsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminSessionsScreen> createState() => _AdminSessionsScreenState();
}

class _AdminSessionsScreenState extends State<AdminSessionsScreen> {
  static const _weekdays = {
    1: 'Monday',
    2: 'Tuesday',
    3: 'Wednesday',
    4: 'Thursday',
    5: 'Friday',
    6: 'Saturday',
    7: 'Sunday',
  };

  final _room = TextEditingController();
  List _offerings = [];
  List _sessions = [];
  int? _offeringId;
  int? _editingSessionId;
  int _weekday = 1;
  TimeOfDay _startsAt = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endsAt = const TimeOfDay(hour: 10, minute: 0);
  bool _loading = true;
  bool _loadingSessions = false;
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
      final offerings = await widget.api.get('/api/v1/offerings') as List;
      if (!mounted) return;
      _offerings = offerings;
      _offeringId = offerings.any((row) => row['id'] == _offeringId)
          ? _offeringId
          : offerings.isEmpty
          ? null
          : offerings.first['id'] as int;
      setState(() => _loading = false);
      final offeringId = _offeringId;
      if (offeringId != null) await _loadSessions(offeringId);
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = error.toString();
        });
      }
    }
  }

  Future<void> _loadSessions(int offeringId) async {
    setState(() {
      _loadingSessions = true;
      _error = null;
    });
    try {
      final sessions =
          await widget.api.get('/api/v1/offerings/$offeringId/sessions')
              as List;
      if (!mounted || _offeringId != offeringId) return;
      setState(() {
        _sessions = sessions;
        _loadingSessions = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingSessions = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _pickTime(bool start) async {
    final value = await showTimePicker(
      context: context,
      initialTime: start ? _startsAt : _endsAt,
    );
    if (value == null || !mounted) return;
    setState(() {
      if (start) {
        _startsAt = value;
      } else {
        _endsAt = value;
      }
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_offeringId == null) return;
    final startMinutes = _startsAt.hour * 60 + _startsAt.minute;
    final endMinutes = _endsAt.hour * 60 + _endsAt.minute;
    if (endMinutes <= startMinutes) {
      setState(() => _error = 'End time must be after start time.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = {
        'weekday': _weekday,
        'starts_at': _apiTime(_startsAt),
        'ends_at': _apiTime(_endsAt),
        'room': _room.text.trim().isEmpty ? null : _room.text.trim(),
      };
      final wasEditing = _editingSessionId != null;
      if (wasEditing) {
        await widget.api.patch('/api/v1/sessions/$_editingSessionId', body);
      } else {
        await widget.api.post('/api/v1/offerings/$_offeringId/sessions', body);
      }
      setState(() {
        _editingSessionId = null;
        _weekday = 1;
        _startsAt = const TimeOfDay(hour: 9, minute: 0);
        _endsAt = const TimeOfDay(hour: 10, minute: 0);
        _room.clear();
      });
      await _loadSessions(_offeringId!);
      if (mounted) {
        showSuccessSnackBar(
          context,
          wasEditing ? 'Schedule updated' : 'Class session added',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _editSession(Map row) {
    TimeOfDay parseTime(String value) {
      final parts = value.split(':').map(int.parse).toList();
      return TimeOfDay(hour: parts[0], minute: parts[1]);
    }

    setState(() {
      _editingSessionId = row['id'] as int;
      _weekday = row['weekday'] as int;
      _startsAt = parseTime(row['starts_at'] as String);
      _endsAt = parseTime(row['ends_at'] as String);
      _room.text = row['room']?.toString() ?? '';
      _error = null;
    });
  }

  Future<void> _deleteSession(Map row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove scheduled class?'),
        content: const Text(
          'This removes the weekly session from the schedule.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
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
      await widget.api.delete('/api/v1/sessions/${row['id']}');
      if (_editingSessionId == row['id']) {
        setState(() {
          _editingSessionId = null;
          _room.clear();
        });
      }
      await _loadSessions(_offeringId!);
      if (mounted) showSuccessSnackBar(context, 'Class session removed');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _apiTime(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}:00';

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Class Schedule')),
    body: _loading
        ? const LoadingState()
        : _loadError != null
        ? ErrorState(message: _loadError!, onRetry: _load)
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                const PageHeader(
                  title: 'Schedule a class',
                  subtitle: 'Add a weekly session to a course offering.',
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  ErrorState(message: _error!),
                ],
                if (_offerings.isEmpty)
                  const EmptyState(
                    message:
                        'Create a course offering before scheduling classes.',
                  )
                else ...[
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader('Session details'),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<int>(
                    initialValue: _offeringId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Course offering',
                    ),
                    items: _offerings
                        .map(
                          (row) => DropdownMenuItem<int>(
                            value: row['id'] as int,
                            child: Text(
                              '${row['course_code']} · ${row['term_name']} · ${row['section']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _offeringId = value;
                              _editingSessionId = null;
                              _room.clear();
                            });
                            _loadSessions(value);
                          },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<int>(
                    initialValue: _weekday,
                    decoration: const InputDecoration(labelText: 'Weekday'),
                    items: _weekdays.entries
                        .map(
                          (entry) => DropdownMenuItem<int>(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _weekday = value ?? 1),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving ? null : () => _pickTime(true),
                          child: Text(
                            'Starts · ${MaterialLocalizations.of(context).formatTimeOfDay(_startsAt)}',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving ? null : () => _pickTime(false),
                          child: Text(
                            'Ends · ${MaterialLocalizations.of(context).formatTimeOfDay(_endsAt)}',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _room,
                    enabled: !_saving,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: 'Room (optional)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _saving
                          ? 'Saving…'
                          : _editingSessionId == null
                          ? 'Add session'
                          : 'Save schedule',
                    ),
                  ),
                  if (_editingSessionId != null)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                              _editingSessionId = null;
                              _weekday = 1;
                              _startsAt = const TimeOfDay(hour: 9, minute: 0);
                              _endsAt = const TimeOfDay(hour: 10, minute: 0);
                              _room.clear();
                            }),
                      child: const Text('Cancel editing'),
                    ),
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader('Scheduled sessions'),
                  const SizedBox(height: AppSpacing.sm),
                  if (_loadingSessions)
                    const Padding(
                      padding: EdgeInsets.all(AppSpacing.md),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_sessions.isEmpty)
                    const EmptyState(
                      message: 'No sessions are scheduled for this offering.',
                      compact: true,
                    )
                  else
                    ..._sessions.map(
                      (row) => Card(
                        child: ListTile(
                          title: Text(
                            '${_weekdays[row['weekday']]} · ${row['starts_at']}–${row['ends_at']}',
                          ),
                          subtitle: Text(row['room'] ?? 'Room not set'),
                          trailing: Wrap(
                            spacing: 0,
                            children: [
                              IconButton(
                                tooltip: 'Edit or reschedule',
                                onPressed: _saving
                                    ? null
                                    : () => _editSession(row),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Remove session',
                                onPressed: _saving
                                    ? null
                                    : () => _deleteSession(row),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
  );
}
