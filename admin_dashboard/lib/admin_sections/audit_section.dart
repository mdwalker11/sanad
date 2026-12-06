import 'package:flutter/material.dart';

import '../admin_data.dart';

/// سجل التدقيق: من قام بالتغيير، الإجراء، الكيان، قبل/بعد، الوقت.
class AuditSection extends StatefulWidget {
  const AuditSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<AuditSection> createState() => _AuditSectionState();
}

class _AuditSectionState extends State<AuditSection> {
  late Future<List<Map<String, dynamic>>> _log;

  @override
  void initState() {
    super.initState();
    _log = widget.source.listAuditLog();
  }

  Future<void> _refresh() async {
    setState(() {
      _log = widget.source.listAuditLog();
    });
    await _log;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _log,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذر تحميل سجل التدقيق'),
                FilledButton(
                  key: const Key('admin_audit_retry'),
                  onPressed: _refresh,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        final entries = snapshot.data ?? const <Map<String, dynamic>>[];
        if (entries.isEmpty) {
          return const Center(child: Text('لا توجد حركات مسجلة بعد'));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final entry = entries[index];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.gavel_outlined),
                  title: Text(
                    '${entry['action']?.toString() ?? '—'} · ${entry['entity']?.toString() ?? '—'}',
                  ),
                  subtitle: Text(
                    'بواسطة: ${entry['actor_id']?.toString() ?? '—'}\n'
                    '${entry['created_at']?.toString() ?? '—'}',
                  ),
                  isThreeLine: true,
                ),
              );
            },
          ),
        );
      },
    );
  }
}
