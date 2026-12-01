import 'package:flutter/material.dart';

import 'admin_create_screens.dart';
import 'admin_enrollments_screen.dart';
import 'admin_faculty_assignments_screen.dart';
import 'admin_list_screen.dart';
import 'admin_reports_screen.dart';
import 'admin_sessions_screen.dart';
import 'admin_users_screen.dart';
import 'services/api_client.dart';
import 'widgets/app_components.dart';

class CollegeAdminDashboard extends StatefulWidget {
  const CollegeAdminDashboard({
    super.key,
    required this.api,
    required this.user,
    required this.colleges,
    required this.users,
    required this.programs,
    required this.terms,
    required this.departments,
    required this.courses,
    required this.offerings,
    required this.notices,
    required this.invoices,
    required this.onRefresh,
  });

  final ApiClient api;
  final Map<String, dynamic> user;
  final List colleges;
  final List users;
  final List programs;
  final List terms;
  final List departments;
  final List courses;
  final List offerings;
  final List notices;
  final List invoices;
  final Future<void> Function() onRefresh;

  @override
  State<CollegeAdminDashboard> createState() => _CollegeAdminDashboardState();
}

class _CollegeAdminDashboardState extends State<CollegeAdminDashboard> {
  static const _blue = Color(0xFF2563EB);
  static const _teal = Color(0xFF00BFA5);
  static const _surface = Color(0xFF1E293B);
  static const _muted = Color(0xFF94A3B8);

  Future<void> _manageUsers() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => AdminUsersScreen(api: widget.api)),
    );
    if (mounted) await widget.onRefresh();
  }

  Future<void> _manageEnrollments() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminEnrollmentsScreen(api: widget.api),
      ),
    );
  }

  Future<void> _manageSessions() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => AdminSessionsScreen(api: widget.api)),
    );
  }

  Future<void> _manageFacultyAssignments() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminFacultyAssignmentsScreen(api: widget.api),
      ),
    );
  }

  Future<void> _manageReports() => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => AdminReportsScreen(api: widget.api)),
  );

  Future<void> _showList(
    String title,
    IconData icon,
    List records,
    String Function(Map<String, dynamic>) titleOf,
    String Function(Map<String, dynamic>) detailOf, {
    String? subtitle,
  }) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminListScreen(
          title: title,
          subtitle: subtitle,
          icon: icon,
          records: records,
          titleOf: titleOf,
          detailOf: detailOf,
        ),
      ),
    );
  }

  Future<void> _create(AdminCreateKind kind) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AdminCreateScreen(api: widget.api, kind: kind),
      ),
    );
    if (created == true && mounted) await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final students = widget.users
        .where((row) => row['role'] == 'student')
        .length;
    final faculty = widget.users
        .where((row) => row['role'] == 'faculty')
        .length;
    final metrics = [
      _MetricData('Students', students, Icons.groups_rounded, _teal),
      _MetricData('Faculty', faculty, Icons.school_rounded, _blue),
      _MetricData(
        'Programs',
        widget.programs.length,
        Icons.account_tree_rounded,
        const Color(0xFFF59E0B),
      ),
      _MetricData(
        'Course Offerings',
        widget.offerings.length,
        Icons.menu_book_rounded,
        const Color(0xFF8B5CF6),
      ),
    ];

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _hero(
                      widget.user['full_name'] as String? ?? 'Administrator',
                    ),
                    const SizedBox(height: 28),
                    _heading('Quick Actions'),
                    const SizedBox(height: 14),
                    _grid(constraints.maxWidth, [
                      _ActionData(
                        'Users',
                        Icons.manage_accounts_rounded,
                        _manageUsers,
                      ),
                      _ActionData(
                        'Colleges',
                        Icons.account_balance_outlined,
                        () => _showList(
                          'Colleges',
                          Icons.account_balance_outlined,
                          widget.colleges,
                          (row) => row['name']?.toString() ?? 'College',
                          (row) => row['code']?.toString() ?? '',
                          subtitle:
                              'Showing the college linked to your account.',
                        ),
                      ),
                      _ActionData(
                        'Departments',
                        Icons.apartment_rounded,
                        () => _showList(
                          'Departments',
                          Icons.apartment_outlined,
                          widget.departments,
                          (row) => row['name']?.toString() ?? 'Department',
                          (row) => row['code']?.toString() ?? '',
                        ),
                      ),
                      _ActionData(
                        'Programs',
                        Icons.account_tree_rounded,
                        () => _showList(
                          'Programs',
                          Icons.account_tree_outlined,
                          widget.programs,
                          (row) => row['name']?.toString() ?? 'Program',
                          (row) =>
                              '${row['code']} · ${row['duration_years']} years',
                        ),
                      ),
                      _ActionData(
                        'Academic Terms',
                        Icons.date_range_rounded,
                        () => _showList(
                          'Academic Terms',
                          Icons.date_range_outlined,
                          widget.terms,
                          (row) => row['name']?.toString() ?? 'Academic term',
                          (row) => '${row['starts_on']} – ${row['ends_on']}',
                        ),
                      ),
                      _ActionData(
                        'Courses',
                        Icons.menu_book_rounded,
                        () => _showList(
                          'Courses',
                          Icons.menu_book_outlined,
                          widget.courses,
                          (row) => row['title']?.toString() ?? 'Course',
                          (row) => '${row['code']} · ${row['credits']} credits',
                        ),
                      ),
                      _ActionData(
                        'Course Offerings',
                        Icons.calendar_month_rounded,
                        () => _showList(
                          'Course Offerings',
                          Icons.calendar_month_outlined,
                          widget.offerings,
                          (row) =>
                              '${row['course_code']} · ${row['course_title']}',
                          (row) =>
                              '${row['term_name']} · Section ${row['section']} · ${row['room'] ?? 'Room TBD'}',
                        ),
                      ),
                      _ActionData(
                        'Notices',
                        Icons.campaign_outlined,
                        () => _showList(
                          'Notices',
                          Icons.campaign_outlined,
                          widget.notices,
                          (row) => row['title']?.toString() ?? 'Notice',
                          (row) => row['body']?.toString() ?? '',
                        ),
                      ),
                      _ActionData(
                        'Invoices',
                        Icons.receipt_long_outlined,
                        () => _showList(
                          'Invoices',
                          Icons.receipt_long_outlined,
                          widget.invoices,
                          (row) => row['description']?.toString() ?? 'Invoice',
                          (row) =>
                              '${row['student_name']} · ${row['term_name']} · ${row['status']} · due ${row['due_on']}',
                        ),
                      ),
                      _ActionData(
                        'Reports & Exports',
                        Icons.file_download_outlined,
                        _manageReports,
                      ),
                      _ActionData(
                        'Add Department',
                        Icons.apartment_rounded,
                        () => _create(AdminCreateKind.department),
                      ),
                      _ActionData(
                        'Add Program',
                        Icons.account_tree_rounded,
                        () => _create(AdminCreateKind.program),
                      ),
                      _ActionData(
                        'Add Academic Term',
                        Icons.date_range_rounded,
                        () => _create(AdminCreateKind.term),
                      ),
                      _ActionData(
                        'Add Course',
                        Icons.menu_book_rounded,
                        () => _create(AdminCreateKind.course),
                      ),
                      _ActionData(
                        'Add Course Offering',
                        Icons.calendar_month_rounded,
                        () => _create(AdminCreateKind.offering),
                      ),
                      _ActionData(
                        'Schedule Classes',
                        Icons.schedule_outlined,
                        _manageSessions,
                      ),
                      _ActionData(
                        'Faculty Assignments',
                        Icons.assignment_ind_outlined,
                        _manageFacultyAssignments,
                      ),
                      _ActionData(
                        'Enroll Students',
                        Icons.how_to_reg_outlined,
                        _manageEnrollments,
                      ),
                      _ActionData(
                        'Create Notice',
                        Icons.campaign_outlined,
                        () => _create(AdminCreateKind.notice),
                      ),
                      _ActionData(
                        'Issue Invoice',
                        Icons.receipt_long_outlined,
                        () => _create(AdminCreateKind.invoice),
                      ),
                    ]),
                    const SizedBox(height: 28),
                    _heading('Key Metrics'),
                    const SizedBox(height: 14),
                    _metricGrid(constraints.maxWidth, metrics),
                    const SizedBox(height: 28),
                    _heading('Operational Summary'),
                    const SizedBox(height: 14),
                    _panel([
                      _SummaryRow(
                        icon: Icons.apartment_outlined,
                        label: 'Departments',
                        value: '${widget.departments.length}',
                      ),
                      _SummaryRow(
                        icon: Icons.menu_book_outlined,
                        label: 'Courses in catalog',
                        value: '${widget.courses.length}',
                      ),
                      _SummaryRow(
                        icon: Icons.campaign_outlined,
                        label: 'College notices',
                        value: '${widget.notices.length}',
                      ),
                    ]),
                    const SizedBox(height: 28),
                    _section(
                      'College Users',
                      widget.users,
                      (row) => _RecordRow(
                        icon: row['role'] == 'faculty'
                            ? Icons.school_outlined
                            : Icons.person_outline_rounded,
                        title: row['full_name']?.toString() ?? 'College user',
                        detail:
                            [
                                  row['role']?.toString() ?? '',
                                  if (row['student_number'] != null)
                                    'Student #${row['student_number']}',
                                  if (row['erp_id'] != null)
                                    'ERP ${row['erp_id']}',
                                  if (row['admission_number'] != null)
                                    'Admission ${row['admission_number']}',
                                  if (row['roll_number'] != null)
                                    'Roll ${row['roll_number']}',
                                  row['email']?.toString(),
                                ]
                                .whereType<String>()
                                .where((item) => item.isNotEmpty)
                                .join(' · '),
                      ),
                    ),
                    _section(
                      'Departments',
                      widget.departments,
                      (row) => _RecordRow(
                        icon: Icons.apartment_outlined,
                        title: row['name']?.toString() ?? 'Department',
                        detail: row['code']?.toString() ?? '',
                      ),
                    ),
                    _section(
                      'Academic Programs',
                      widget.programs,
                      (row) => _RecordRow(
                        icon: Icons.account_tree_outlined,
                        title: row['name']?.toString() ?? 'Program',
                        detail:
                            '${row['code']} · ${row['duration_years']} years',
                      ),
                    ),
                    _section(
                      'Academic Terms',
                      widget.terms,
                      (row) => _RecordRow(
                        icon: Icons.date_range_outlined,
                        title: row['name']?.toString() ?? 'Academic term',
                        detail: '${row['starts_on']} – ${row['ends_on']}',
                      ),
                    ),
                    _section(
                      'Course Catalog',
                      widget.courses,
                      (row) => _RecordRow(
                        icon: Icons.menu_book_outlined,
                        title: row['title']?.toString() ?? 'Course',
                        detail: '${row['code']} · ${row['credits']} credits',
                      ),
                    ),
                    _section(
                      'Course Offerings',
                      widget.offerings,
                      (row) => _RecordRow(
                        icon: Icons.calendar_month_outlined,
                        title: '${row['course_code']} · ${row['course_title']}',
                        detail:
                            '${row['term_name']} · Section ${row['section']} · ${row['room'] ?? 'Room TBD'}',
                      ),
                    ),
                    _section(
                      'College Notices',
                      widget.notices,
                      (row) => _RecordRow(
                        icon: Icons.campaign_outlined,
                        title: row['title']?.toString() ?? 'Notice',
                        detail: row['body']?.toString() ?? '',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hero(String name) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_blue, Color(0xFF334155)],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Admin Dashboard',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Welcome back, $name. Manage your college from one place.',
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _HeroChip('${widget.users.length} users'),
            _HeroChip('${widget.departments.length} departments'),
            _HeroChip('${widget.offerings.length} course offerings'),
          ],
        ),
      ],
    ),
  );

  Widget _heading(String title) => SectionHeader(title);

  Widget _grid(double width, List<_ActionData> actions) => GridView.count(
    crossAxisCount: width >= 1100
        ? 4
        : width >= 720
        ? 3
        : 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    crossAxisSpacing: 14,
    mainAxisSpacing: 14,
    mainAxisExtent: 116,
    children: actions
        .map(
          (action) => Card(
            color: _surface,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: action.onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(action.icon, color: _blue, size: 25),
                    const Spacer(),
                    Text(
                      action.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        )
        .toList(),
  );

  Widget _metricGrid(double width, List<_MetricData> metrics) => GridView.count(
    crossAxisCount: width >= 1100
        ? 4
        : width >= 720
        ? 3
        : 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    crossAxisSpacing: 14,
    mainAxisSpacing: 14,
    mainAxisExtent: 148,
    children: metrics
        .map(
          (metric) => Card(
            color: _surface,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: metric.color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(metric.icon, color: metric.color),
                  ),
                  const Spacer(),
                  Text(
                    '${metric.value}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(metric.label, style: const TextStyle(color: _muted)),
                ],
              ),
            ),
          ),
        )
        .toList(),
  );

  Widget _panel(List<Widget> rows) => Card(
    color: _surface,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          rows[i],
          if (i < rows.length - 1) const Divider(height: 1, indent: 56),
        ],
      ],
    ),
  );

  Widget _section(
    String title,
    List items,
    Widget Function(dynamic row) buildRow,
  ) => Container(
    margin: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _heading(title)),
            Text('${items.length}', style: const TextStyle(color: _muted)),
          ],
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const EmptyState(message: 'No records yet.', compact: true)
        else
          _panel(items.map(buildRow).toList()),
      ],
    ),
  );
}

class _HeroChip extends StatelessWidget {
  const _HeroChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(label, style: const TextStyle(fontSize: 12)),
  );
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        Icon(icon, color: const Color(0xFF2563EB), size: 20),
        const SizedBox(width: 14),
        Expanded(
          child: Text(label, style: const TextStyle(color: Color(0xFF94A3B8))),
        ),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFF2563EB).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: const Color(0xFF2563EB)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _ActionData {
  const _ActionData(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class _MetricData {
  const _MetricData(this.label, this.value, this.icon, this.color);
  final String label;
  final int value;
  final IconData icon;
  final Color color;
}
