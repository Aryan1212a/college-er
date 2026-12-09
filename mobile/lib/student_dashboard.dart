import 'package:flutter/material.dart';

import 'assignment_screens.dart';
import 'course_materials_screen.dart';
import 'services/api_client.dart';
import 'student_pages.dart';
import 'profile_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/app_components.dart';

class CollegeStudentDashboard extends StatefulWidget {
  const CollegeStudentDashboard({
    super.key,
    required this.api,
    required this.user,
    required this.programs,
    required this.offerings,
    required this.notices,
    required this.schedule,
    required this.grades,
    required this.invoices,
    required this.attendance,
    required this.onRefresh,
  });

  final Map<String, dynamic> user;
  final ApiClient api;
  final List programs;
  final List offerings;
  final List notices;
  final List schedule;
  final List grades;
  final List invoices;
  final List attendance;
  final Future<void> Function() onRefresh;

  @override
  State<CollegeStudentDashboard> createState() =>
      _CollegeStudentDashboardState();
}

class _CollegeStudentDashboardState extends State<CollegeStudentDashboard> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final present = widget.attendance
        .where((item) => item['status'] == 'present')
        .length;
    final attendancePct = widget.attendance.isEmpty
        ? 'No records'
        : '${(present * 100 / widget.attendance.length).toStringAsFixed(0)}%';
    final openInvoices = widget.invoices
        .where((item) => item['status'] != 'paid')
        .length;
    final programName = widget.programs.isEmpty
        ? 'No degree program assigned'
        : widget.programs.first['name']?.toString() ?? 'Degree program';

    return Scaffold(
      body: _selectedTab == 0
          ? SafeArea(
              child: RefreshIndicator(
                onRefresh: widget.onRefresh,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 112),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _WelcomeCard(
                          name:
                              widget.user['full_name']?.toString() ?? 'Student',
                          program: programName,
                          attendance: attendancePct,
                        ),
                        const SizedBox(height: 24),
                        const SectionHeader('Quick Actions'),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final columns = constraints.maxWidth >= 1100
                                ? 4
                                : constraints.maxWidth >= 720
                                ? 3
                                : 2;
                            return GridView.count(
                              crossAxisCount: columns,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                              childAspectRatio: constraints.maxWidth < 360
                                  ? 1.05
                                  : 1.35,
                              children: [
                                _ActionCard(
                                  Icons.school_outlined,
                                  'Academics',
                                  () => _open(
                                    StudentAcademicsScreen(api: widget.api),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.schedule_outlined,
                                  'Schedule',
                                  () => _open(
                                    StudentScheduleScreen(api: widget.api),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.grading_outlined,
                                  'Grades',
                                  () => _open(
                                    StudentGradesScreen(api: widget.api),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.assignment_outlined,
                                  'Assignments',
                                  () => _open(
                                    StudentAssignmentsScreen(api: widget.api),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.article_outlined,
                                  'Academic Record',
                                  () => _open(
                                    StudentTranscriptScreen(api: widget.api),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.menu_book_outlined,
                                  'Learning materials',
                                  () => _open(
                                    StudentLearningMaterialsScreen(
                                      api: widget.api,
                                      offerings: widget.offerings,
                                    ),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.notifications_outlined,
                                  'Notices',
                                  () => _open(
                                    StudentNoticesScreen(api: widget.api),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.person_outline,
                                  'Profile',
                                  () => _open(ProfileScreen(api: widget.api)),
                                ),
                                _ActionCard(
                                  Icons.fact_check_outlined,
                                  'Attendance',
                                  () => _open(
                                    StudentAttendanceScreen(api: widget.api),
                                  ),
                                ),
                                _ActionCard(
                                  Icons.receipt_long_outlined,
                                  'Invoices',
                                  () => _open(
                                    StudentInvoicesScreen(api: widget.api),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                        const SectionHeader('Key Metrics'),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, constraints) => GridView.count(
                            crossAxisCount: constraints.maxWidth >= 900 ? 4 : 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                            childAspectRatio: constraints.maxWidth >= 600
                                ? 1.8
                                : 1.45,
                            children: [
                              _MetricCard(
                                'Courses',
                                '${widget.offerings.length}',
                                Icons.menu_book_outlined,
                                AppColors.primary,
                              ),
                              _MetricCard(
                                'Attendance',
                                attendancePct,
                                Icons.fact_check_outlined,
                                AppColors.teal,
                              ),
                              _MetricCard(
                                'Grades',
                                '${widget.grades.length}',
                                Icons.grading_outlined,
                                AppColors.warning,
                              ),
                              _MetricCard(
                                'Open invoices',
                                '$openInvoices',
                                Icons.receipt_long_outlined,
                                AppColors.error,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const SectionHeader('My Schedule'),
                        const SizedBox(height: 16),
                        _SectionCard(
                          child: widget.schedule.isEmpty
                              ? const EmptyState(
                                  message: 'No classes are scheduled yet.',
                                  compact: true,
                                )
                              : Column(
                                  children: widget.schedule
                                      .map(
                                        (row) => _InfoRow(
                                          icon: Icons.schedule_rounded,
                                          title:
                                              '${row['course_code']} · ${row['course_title']}',
                                          detail:
                                              '${formatErpWeekday(row['weekday'])} · ${formatErpTime(context, row['starts_at'])}–${formatErpTime(context, row['ends_at'])} · ${row['room'] ?? 'Room TBD'}',
                                        ),
                                      )
                                      .toList(),
                                ),
                        ),
                        const SizedBox(height: 24),
                        const SectionHeader('Recent Grades'),
                        const SizedBox(height: 16),
                        _SectionCard(
                          child: widget.grades.isEmpty
                              ? const EmptyState(
                                  message: 'No grades have been posted yet.',
                                  compact: true,
                                )
                              : Column(
                                  children: widget.grades
                                      .take(4)
                                      .map(
                                        (row) => _InfoRow(
                                          icon: Icons
                                              .assignment_turned_in_outlined,
                                          title:
                                              row['assessment_title']
                                                  ?.toString() ??
                                              'Assessment ${row['assessment_id']}',
                                          detail:
                                              '${row['course_code']} · Score ${row['score']} / ${row['max_score']}${row['due_on'] == null ? '' : ' · due ${formatErpDate(context, row['due_on'])}'}',
                                        ),
                                      )
                                      .toList(),
                                ),
                        ),
                        const SizedBox(height: 24),
                        SectionHeader('Fee Invoices ($openInvoices open)'),
                        const SizedBox(height: 16),
                        _SectionCard(
                          child: widget.invoices.isEmpty
                              ? const EmptyState(
                                  message: 'No invoices are available.',
                                  compact: true,
                                )
                              : Column(
                                  children: widget.invoices
                                      .take(4)
                                      .map(
                                        (row) => _InfoRow(
                                          icon: Icons.receipt_long_outlined,
                                          title:
                                              row['description']?.toString() ??
                                              'Invoice',
                                          detail:
                                              'Amount ${formatErpAmount(row['amount'])} · due ${formatErpDate(context, row['due_on'])}',
                                          badge: row['status']?.toString(),
                                        ),
                                      )
                                      .toList(),
                                ),
                        ),
                        const SizedBox(height: 24),
                        const SectionHeader('College Notices'),
                        const SizedBox(height: 16),
                        _SectionCard(
                          child: widget.notices.isEmpty
                              ? const EmptyState(
                                  message: 'There are no college notices.',
                                  compact: true,
                                )
                              : Column(
                                  children: widget.notices
                                      .take(4)
                                      .map(
                                        (row) => _InfoRow(
                                          icon: Icons.campaign_outlined,
                                          title:
                                              row['title']?.toString() ??
                                              'Notice',
                                          detail: row['body']?.toString() ?? '',
                                          maxDetailLines: 2,
                                        ),
                                      )
                                      .toList(),
                                ),
                        ),
                        const SizedBox(height: 24),
                        const SectionHeader('Student Profile'),
                        const SizedBox(height: 16),
                        _SectionCard(
                          child: Column(
                            children: [
                              _InfoRow(
                                icon: Icons.person_outline,
                                title:
                                    widget.user['full_name']?.toString() ??
                                    'Student',
                                detail: widget.user['email']?.toString() ?? '',
                              ),
                              _InfoRow(
                                icon: Icons.verified_user_outlined,
                                title: 'Account status',
                                detail: '',
                                badge: widget.user['active'] == true
                                    ? 'Active'
                                    : 'Inactive',
                              ),
                              if (widget.user['student_number'] != null)
                                _InfoRow(
                                  icon: Icons.badge_outlined,
                                  title: 'Student number',
                                  detail: widget.user['student_number']
                                      .toString(),
                                ),
                              if (widget.user['erp_id'] != null)
                                _InfoRow(
                                  icon: Icons.fingerprint,
                                  title: 'ERP ID',
                                  detail: widget.user['erp_id'].toString(),
                                ),
                              if (widget.user['admission_number'] != null)
                                _InfoRow(
                                  icon: Icons.assignment_ind_outlined,
                                  title: 'Admission number',
                                  detail: widget.user['admission_number']
                                      .toString(),
                                ),
                              if (widget.user['roll_number'] != null)
                                _InfoRow(
                                  icon: Icons.format_list_numbered,
                                  title: 'Roll number',
                                  detail: widget.user['roll_number'].toString(),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const SectionHeader('My Academics'),
                        const SizedBox(height: 16),
                        _SectionCard(
                          child:
                              widget.programs.isEmpty &&
                                  widget.offerings.isEmpty
                              ? const EmptyState(
                                  message: 'No academic records are available.',
                                  compact: true,
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final program in widget.programs)
                                      _InfoRow(
                                        icon: Icons.school_outlined,
                                        title:
                                            program['name']?.toString() ??
                                            'Program',
                                        detail: 'Code ${program['code']}',
                                        badge: program['status']?.toString(),
                                      ),
                                    for (final offering
                                        in widget.offerings.take(6))
                                      _InfoRow(
                                        icon: Icons.menu_book_outlined,
                                        title:
                                            offering['course_title']
                                                ?.toString() ??
                                            'Course',
                                        detail:
                                            '${offering['course_code']} · ${offering['term_name']} · Section ${offering['section']}',
                                      ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : switch (_selectedTab) {
              1 => StudentAcademicsScreen(api: widget.api),
              2 => StudentScheduleScreen(api: widget.api),
              3 => StudentNoticesScreen(api: widget.api),
              4 => ProfileScreen(api: widget.api, showAppBar: false),
              5 => StudentAssignmentsScreen(api: widget.api),
              _ => const SizedBox.shrink(),
            },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            label: 'Academics',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            label: 'Schedule',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            label: 'Notices',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            label: 'Assignments',
          ),
        ],
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
      ),
    );
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({
    required this.name,
    required this.program,
    required this.attendance,
  });
  final String name;
  final String program;
  final String attendance;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: const LinearGradient(
        colors: [AppColors.primary, AppColors.surfaceRaised],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Welcome, $name',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          program,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: Colors.white70),
        ),
        const SizedBox(height: AppSpacing.xl),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text('Attendance $attendance'),
        ),
      ],
    ),
  );
}

class _ActionCard extends StatelessWidget {
  const _ActionCard(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.primaryLight),
            ),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ),
    ),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard(this.label, this.value, this.icon, this.accent);
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(icon, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Text(value, style: Theme.of(context).textTheme.headlineSmall),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.detail,
    this.badge,
    this.maxDetailLines,
  });
  final IconData icon;
  final String title;
  final String detail;
  final String? badge;
  final int? maxDetailLines;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.primaryLight),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.bodyMedium),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  detail,
                  maxLines: maxDetailLines,
                  overflow: maxDetailLines == null
                      ? null
                      : TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        if (badge != null) ...[
          const SizedBox(width: AppSpacing.sm),
          StudentStatusBadge(badge!),
        ],
      ],
    ),
  );
}
