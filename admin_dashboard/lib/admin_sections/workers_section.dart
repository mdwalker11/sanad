import 'package:flutter/material.dart';

import '../admin_data.dart';

/// إدارة العاملين: قائمة بانتظار المراجعة + اعتماد/رفض عبر RPC مدقق.
class WorkersSection extends StatefulWidget {
  const WorkersSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<WorkersSection> createState() => _WorkersSectionState();
}

class _WorkersSectionState extends State<WorkersSection> {
  late Future<List<Map<String, dynamic>>> _pending;

  @override
  void initState() {
    super.initState();
    _pending = widget.source.listPendingWorkers();
  }

  Future<void> _refresh() async {
    setState(() {
      _pending = widget.source.listPendingWorkers();
    });
    await _pending;
  }

  Future<void> _review(Map<String, dynamic> worker, String status) async {
    try {
      await widget.source.setWorkerVerification(
        worker['user_id'].toString(),
        status,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'approved'
                ? 'تم اعتماد العامل وإشعاره'
                : 'تم رفض العامل وإشعاره',
          ),
        ),
      );
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تنفيذ المراجعة، حاول مجدداً')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _pending,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذر تحميل العاملين'),
                FilledButton(
                  key: const Key('admin_workers_retry'),
                  onPressed: _refresh,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        final workers = snapshot.data ?? const <Map<String, dynamic>>[];
        if (workers.isEmpty) {
          return const Center(child: Text('لا يوجد عاملون بانتظار المراجعة ✅'));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: workers.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final worker = workers[index];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.engineering_outlined),
                  title: Text(worker['user_id'].toString()),
                  subtitle: Text(
                    'الحالة: ${worker['verification_status']?.toString() ?? 'pending'}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        key: Key('admin_approve_worker_$index'),
                        onPressed: () => _review(worker, 'approved'),
                        child: const Text('اعتماد'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        key: Key('admin_reject_worker_$index'),
                        onPressed: () => _review(worker, 'rejected'),
                        child: const Text('رفض'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
