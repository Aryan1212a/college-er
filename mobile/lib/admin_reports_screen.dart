import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'services/api_client.dart';

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  String? _loading;
  String? _error;

  Future<void> _export(String type, String title) async {
    setState(() {
      _loading = type;
      _error = null;
    });
    try {
      final csv = await widget.api.getText('/api/v1/reports/$type.csv');
      await SharePlus.instance.share(
        ShareParams(
          title: title,
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(csv)),
              mimeType: 'text/csv',
            ),
          ],
          fileNameOverrides: ['$type.csv'],
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reports & Exports')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Export college records as CSV files.'),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        for (final report in const [
          ('attendance', 'Attendance', Icons.fact_check_outlined),
          ('enrollments', 'Enrollments', Icons.groups_outlined),
          ('grades', 'Grades', Icons.grade_outlined),
          ('invoices', 'Invoices', Icons.receipt_long_outlined),
        ])
          Card(
            child: ListTile(
              leading: Icon(report.$3),
              title: Text(report.$2),
              trailing: _loading == report.$1
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.file_download_outlined),
              onTap: _loading == null
                  ? () => _export(report.$1, report.$2)
                  : null,
            ),
          ),
      ],
    ),
  );
}
