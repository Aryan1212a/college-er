import 'package:flutter/material.dart';

import 'attendance_qr_screens.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

typedef _StudentLoader = Future<List<dynamic>> Function(ApiClient api);
typedef _StudentRowBuilder =
    Widget Function(BuildContext context, Map<String, dynamic> row);

class StudentAcademicsScreen extends StatelessWidget {
  const StudentAcademicsScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'Academics',
    emptyMessage:
        'No departments, courses, or enrollment records are available.',
    load: (api) async {
      final results = await Future.wait([
        api.get('/api/v1/departments'),
        api.get('/api/v1/me/programs'),
        api.get('/api/v1/courses'),
        api.get('/api/v1/offerings'),
      ]);
      final departments = results[0] as List;
      final programs = results[1] as List;
      final departmentNames = {
        for (final row in departments) row['id'] as int: row['name'] as String,
      };
      final courses = results[2] as List;
      final offerings = results[3] as List;
      if (departments.isEmpty &&
          programs.isEmpty &&
          courses.isEmpty &&
          offerings.isEmpty) {
        return [];
      }
      final courseCounts = <int, int>{};
      for (final course in courses) {
        final departmentId = course['department_id'] as int;
        courseCounts.update(
          departmentId,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
      return [
        {'_section': 'Enrolled Programs'},
        ...programs.map(
          (row) => {...Map<String, dynamic>.from(row), '_kind': 'program'},
        ),
        {'_section': 'Departments'},
        ...departments.map(
          (row) => {
            ...Map<String, dynamic>.from(row),
            '_kind': 'department',
            'course_count': courseCounts[row['id']] ?? 0,
          },
        ),
        {'_section': 'Course Catalog'},
        ...courses.map(
          (row) => {
            ...Map<String, dynamic>.from(row),
            '_kind': 'catalog_course',
            'department_name':
                departmentNames[row['department_id']] ?? 'Department',
          },
        ),
        {'_section': 'Current Offerings'},
        ...offerings.map(
          (row) => {...Map<String, dynamic>.from(row), '_kind': 'offering'},
        ),
      ];
    },
    itemBuilder: (context, row) {
      if (row['_kind'] == 'department') {
        return _StudentTile(
          icon: Icons.account_balance_outlined,
          title: '${row['code']} · ${row['name']}',
          detail: '${row['course_count']} courses in this department',
        );
      }
      if (row['_kind'] == 'program') {
        return _StudentTile(
          icon: Icons.school_outlined,
          title: row['name']?.toString() ?? 'Degree program',
          detail:
              'Code ${row['code']} · started ${formatErpDate(context, row['started_on'])}',
          badge: row['status']?.toString(),
        );
      }
      if (row['_kind'] == 'catalog_course') {
        return _StudentTile(
          icon: Icons.menu_book_outlined,
          title: '${row['code']} · ${row['title']}',
          detail: '${row['credits']} credits · ${row['department_name']}',
        );
      }
      return _StudentTile(
        icon: Icons.menu_book_outlined,
        title: '${row['course_code']} · ${row['course_title']}',
        detail:
            '${row['term_name']} · Section ${row['section']} · ${row['room'] ?? 'Room TBD'}',
      );
    },
  );
}

class StudentScheduleScreen extends StatelessWidget {
  const StudentScheduleScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'Schedule',
    emptyMessage: 'No class sessions are scheduled.',
    load: (api) async => await api.get('/api/v1/me/schedule') as List,
    itemBuilder: (context, row) => _StudentTile(
      icon: Icons.schedule_outlined,
      title:
          '${formatErpWeekday(row['weekday'])} · ${row['course_code']} ${row['course_title']}',
      detail:
          '${formatErpTime(context, row['starts_at'])}–${formatErpTime(context, row['ends_at'])} · ${row['room'] ?? 'Room TBD'} · ${row['term_name']} · Section ${row['section']}',
    ),
  );
}

class StudentGradesScreen extends StatelessWidget {
  const StudentGradesScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'Grades',
    emptyMessage: 'No grades have been posted.',
    load: (api) async => await api.get('/api/v1/me/grades') as List,
    itemBuilder: (context, row) => _StudentTile(
      icon: Icons.grading_outlined,
      title:
          row['assessment_title']?.toString() ??
          'Assessment ${row['assessment_id']}',
      detail:
          '${row['course_code']} · ${row['course_title']} · Score ${row['score']} / ${row['max_score']}${row['due_on'] == null ? '' : ' · due ${formatErpDate(context, row['due_on'])}'}',
    ),
  );
}

class StudentTranscriptScreen extends StatelessWidget {
  const StudentTranscriptScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'Academic Record',
    emptyMessage: 'No course enrollments are available.',
    load: (api) async => await api.get('/api/v1/me/transcript') as List,
    itemBuilder: (context, row) {
      final assessments = row['assessments'] as List;
      final percentage = row['percentage'];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StudentTile(
            icon: Icons.menu_book_outlined,
            title: '${row['course_code']} · ${row['course_title']}',
            detail: '${row['term_name']} · ${row['credits']} credits',
            badge: row['enrollment_status']?.toString(),
          ),
          if (percentage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Points earned: ${row['earned']} / ${row['possible']} ($percentage%)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SectionHeader('Assessments'),
          ),
          if (assessments.isEmpty)
            const EmptyState(message: 'No grades posted.', compact: true)
          else
            ...assessments.map(
              (assessment) => _StudentTile(
                icon: Icons.grading_outlined,
                title: assessment['title']?.toString() ?? 'Assessment',
                detail:
                    'Score ${assessment['score']} / ${assessment['max_score']}${assessment['due_on'] == null ? '' : ' · due ${formatErpDate(context, assessment['due_on'])}'}',
              ),
            ),
        ],
      );
    },
  );
}

class StudentAttendanceScreen extends StatelessWidget {
  const StudentAttendanceScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'Attendance',
    emptyMessage: 'No attendance has been recorded.',
    appBarActionsBuilder: (context, reload) => [
      IconButton(
        tooltip: 'Scan attendance QR code',
        icon: const Icon(Icons.qr_code_scanner),
        onPressed: () async {
          final checkedIn = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => StudentAttendanceQrScanner(api: api),
            ),
          );
          if (checkedIn == true && context.mounted) {
            await reload();
            if (context.mounted) {
              showSuccessSnackBar(context, 'Attendance marked present');
            }
          }
        },
      ),
    ],
    load: (api) async => await api.get('/api/v1/me/attendance') as List,
    itemBuilder: (context, row) => _StudentTile(
      icon: Icons.fact_check_outlined,
      title: '${row['course_code']} · ${row['course_title']}',
      detail:
          '${formatErpDate(context, row['attended_on'])} · Section ${row['section']}',
      badge: row['status']?.toString(),
    ),
  );
}

class StudentInvoicesScreen extends StatelessWidget {
  const StudentInvoicesScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'Fee Invoices',
    emptyMessage: 'No invoices are available.',
    load: (api) async => await api.get('/api/v1/me/invoices') as List,
    itemBuilder: (context, row) => _StudentTile(
      icon: Icons.receipt_long_outlined,
      title: row['description']?.toString() ?? 'Invoice',
      detail:
          'Amount ${formatErpAmount(row['amount'])} · due ${formatErpDate(context, row['due_on'])}',
      badge: row['status']?.toString(),
    ),
  );
}

class StudentNoticesScreen extends StatelessWidget {
  const StudentNoticesScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'College Notices',
    emptyMessage: 'There are no notices for students.',
    load: (api) async => await api.get('/api/v1/notices') as List,
    itemBuilder: (context, row) => _StudentTile(
      icon: Icons.campaign_outlined,
      title: row['title']?.toString() ?? 'Notice',
      detail: row['body']?.toString() ?? '',
    ),
  );
}

class StudentProfileScreen extends StatelessWidget {
  const StudentProfileScreen({super.key, required this.api});
  final ApiClient api;

  @override
  Widget build(BuildContext context) => _StudentDataScreen(
    api: api,
    title: 'My Profile',
    emptyMessage: 'Student profile is unavailable.',
    load: (api) async => [await api.get('/api/v1/auth/me')],
    itemBuilder: (context, row) => Column(
      children: [
        _StudentTile(
          icon: Icons.person_outline,
          title: row['full_name']?.toString() ?? 'Student',
          detail: row['email']?.toString() ?? '',
        ),
        if (row['student_number'] != null)
          _StudentTile(
            icon: Icons.badge_outlined,
            title: 'Student number',
            detail: row['student_number'].toString(),
          ),
        if (row['erp_id'] != null)
          _StudentTile(
            icon: Icons.fingerprint,
            title: 'ERP ID',
            detail: row['erp_id'].toString(),
          ),
        if (row['admission_number'] != null)
          _StudentTile(
            icon: Icons.assignment_ind_outlined,
            title: 'Admission number',
            detail: row['admission_number'].toString(),
          ),
        if (row['roll_number'] != null)
          _StudentTile(
            icon: Icons.format_list_numbered,
            title: 'Roll number',
            detail: row['roll_number'].toString(),
          ),
        _StudentTile(
          icon: Icons.verified_user_outlined,
          title: 'Account status',
          detail: '',
          badge: row['active'] == true ? 'Active' : 'Inactive',
        ),
      ],
    ),
  );
}

class _StudentDataScreen extends StatefulWidget {
  const _StudentDataScreen({
    required this.api,
    required this.title,
    required this.emptyMessage,
    required this.load,
    required this.itemBuilder,
    this.appBarActionsBuilder,
  });

  final ApiClient api;
  final String title;
  final String emptyMessage;
  final _StudentLoader load;
  final _StudentRowBuilder itemBuilder;
  final List<Widget> Function(
    BuildContext context,
    Future<void> Function() reload,
  )?
  appBarActionsBuilder;

  @override
  State<_StudentDataScreen> createState() => _StudentDataScreenState();
}

class _StudentDataScreenState extends State<_StudentDataScreen> {
  late Future<List<dynamic>> _data = widget.load(widget.api);

  Future<void> _reload() async {
    final next = widget.load(widget.api);
    setState(() => _data = next);
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      actions: widget.appBarActionsBuilder?.call(context, _reload),
    ),
    body: FutureBuilder<List<dynamic>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ErrorState(
            message: snapshot.error.toString(),
            onRetry: _reload,
          );
        }
        if (!snapshot.hasData) {
          return const LoadingState();
        }
        final rows = snapshot.data!;
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: rows.isEmpty
                ? [EmptyState(message: widget.emptyMessage)]
                : rows.map((item) {
                    final row = Map<String, dynamic>.from(item as Map);
                    if (row['_section'] != null) {
                      return Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacing.lg,
                          bottom: AppSpacing.sm,
                        ),
                        child: SectionHeader(row['_section'].toString()),
                      );
                    }
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        child: widget.itemBuilder(context, row),
                      ),
                    );
                  }).toList(),
          ),
        );
      },
    ),
  );
}

class _StudentTile extends StatelessWidget {
  const _StudentTile({
    required this.icon,
    required this.title,
    required this.detail,
    this.badge,
  });
  final IconData icon;
  final String title;
  final String detail;
  final String? badge;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    subtitle: detail.isEmpty ? null : Text(detail),
    trailing: badge == null ? null : StudentStatusBadge(badge!),
  );
}

class StudentStatusBadge extends StatelessWidget {
  const StudentStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status.toLowerCase()) {
      'present' || 'paid' || 'active' || 'enrolled' => AppColors.teal,
      'absent' || 'unpaid' || 'inactive' || 'dropped' => AppColors.error,
      'excused' || 'pending' => AppColors.warning,
      _ => AppColors.primaryLight,
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Text(
        _titleCase(status),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
      ),
    );
  }
}

String formatErpDate(BuildContext context, dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  return date == null
      ? value?.toString() ?? 'Date unavailable'
      : MaterialLocalizations.of(context).formatMediumDate(date);
}

String formatErpTime(BuildContext context, dynamic value) {
  final parts = value?.toString().split(':') ?? const <String>[];
  if (parts.length < 2) return value?.toString() ?? 'Time unavailable';
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour > 23 || minute > 59) {
    return value.toString();
  }
  return TimeOfDay(hour: hour, minute: minute).format(context);
}

String formatErpAmount(dynamic value) {
  final amount = num.tryParse(value?.toString() ?? '');
  return amount == null
      ? value?.toString() ?? 'Amount unavailable'
      : amount.toStringAsFixed(2);
}

String _titleCase(String value) => value.isEmpty
    ? value
    : '${value[0].toUpperCase()}${value.substring(1).toLowerCase()}';

String formatErpWeekday(dynamic value) => switch (value) {
  1 => 'Monday',
  2 => 'Tuesday',
  3 => 'Wednesday',
  4 => 'Thursday',
  5 => 'Friday',
  6 => 'Saturday',
  7 => 'Sunday',
  _ => 'Day $value',
};
