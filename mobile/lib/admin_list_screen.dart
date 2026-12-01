import 'package:flutter/material.dart';

import 'widgets/app_components.dart';

class AdminListScreen extends StatelessWidget {
  const AdminListScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.records,
    required this.titleOf,
    required this.detailOf,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final List records;
  final String Function(Map<String, dynamic>) titleOf;
  final String Function(Map<String, dynamic>) detailOf;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: records.isEmpty
        ? EmptyState(message: 'No ${title.toLowerCase()} found.')
        : ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: records.length + (subtitle == null ? 0 : 1),
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (subtitle != null && index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                );
              }
              final record = Map<String, dynamic>.from(
                records[index - (subtitle == null ? 0 : 1)] as Map,
              );
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(icon),
                  title: Text(titleOf(record)),
                  subtitle: Text(detailOf(record)),
                ),
              );
            },
          ),
  );
}
