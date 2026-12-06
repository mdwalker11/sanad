import 'package:flutter/material.dart';

import '../admin_data.dart';

/// الشكاوى: العرض + تحويل للتحقيق + حل/رفض مع تسجيل الإجراء الإداري.
class ComplaintsSection extends StatefulWidget {
  const ComplaintsSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<ComplaintsSection> createState() => _ComplaintsSectionState();
}

class _ComplaintsSectionState extends State<ComplaintsSection> {
  late Future<List<Map<String, dynamic>>> _complaints;

  @override
  void initState() {
    super.initState();
    _complaints = widget.source.listComplaints();
  }

  Future<void> _refresh() async {
    setState(() {
      _complaints = widget.source.listComplaints();
    });
    await _complaints;
  }

  Future<void> _resolve(Map<String, dynamic> complaint, String status) async {
    final resolution = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          status == 'resolved'
              ? 'حل الشكوى'
              : status == 'investigating'
              ? 'تحويل الشكوى للتحقيق'
              : 'رفض الشكوى',
        ),
        content: TextField(
          key: const Key('admin_complaint_resolution_field'),
          controller: resolution,
          decoration: const InputDecoration(
            labelText: 'الإجراء الإداري (يُسجل في السجل)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تنفيذ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.source.resolveComplaint(
        complaint['id'].toString(),
        status,
        resolution.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء')));
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تنفيذ الإجراء، حاول مجدداً')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _complaints,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذر تحميل الشكاوى'),
                FilledButton(
                  key: const Key('admin_complaints_retry'),
                  onPressed: _refresh,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        final complaints = snapshot.data ?? const <Map<String, dynamic>>[];
        if (complaints.isEmpty) {
          return const Center(child: Text('لا توجد شكاوى'));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: complaints.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final complaint = complaints[index];
              final status = complaint['status']?.toString() ?? 'open';
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.report_outlined),
                  title: Text(
                    complaint['body']?.toString() ?? 'شكوى',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text('الحالة: $status'),
                  trailing: PopupMenuButton<String>(
                    key: Key('admin_complaint_menu_$index'),
                    onSelected: (value) => _resolve(complaint, value),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'investigating',
                        child: Text('تحويل للتحقيق'),
                      ),
                      const PopupMenuItem(
                        value: 'resolved',
                        child: Text('حل الشكوى'),
                      ),
                      const PopupMenuItem(
                        value: 'rejected',
                        child: Text('رفض الشكوى'),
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
