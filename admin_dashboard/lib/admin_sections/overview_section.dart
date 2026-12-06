import 'package:flutter/material.dart';

import '../admin_data.dart';

/// مؤشرات التشغيل من admin_dashboard_stats: العملاء، العاملون، بانتظار
/// المراجعة، الطلبات المفتوحة، الشكاوى المفتوحة، إيراد العمولات،
/// التسويات المستحقة والمدفوعة، آخر نشاط إداري.
class OverviewSection extends StatefulWidget {
  const OverviewSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<OverviewSection> createState() => _OverviewSectionState();
}

class _OverviewSectionState extends State<OverviewSection> {
  late Future<Map<String, dynamic>> _stats;

  @override
  void initState() {
    super.initState();
    _stats = widget.source.loadStats();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _stats,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذر تحميل المؤشرات'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => setState(() {
                    _stats = widget.source.loadStats();
                  }),
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        final stats = snapshot.data ?? const <String, dynamic>{};
        num value(String key) => (stats[key] as num?) ?? 0;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _Kpi(
                  'العملاء',
                  value('customers'),
                  Icons.people_outline,
                  'kpi_customers',
                ),
                _Kpi(
                  'العاملون',
                  value('workers'),
                  Icons.engineering_outlined,
                  'kpi_workers',
                ),
                _Kpi(
                  'بانتظار المراجعة',
                  value('workers_pending_review'),
                  Icons.pending_actions_outlined,
                  'kpi_pending_workers',
                ),
                _Kpi(
                  'طلبات مفتوحة',
                  value('orders_open'),
                  Icons.receipt_long_outlined,
                  'kpi_open_orders',
                ),
                _Kpi(
                  'شكاوى مفتوحة',
                  value('complaints_open'),
                  Icons.report_outlined,
                  'kpi_open_complaints',
                ),
                _Kpi(
                  'إيراد العمولات',
                  value('commission_revenue'),
                  Icons.savings_outlined,
                  'kpi_commission',
                  suffix: ' د.ل',
                ),
                _Kpi(
                  'تسويات مستحقة',
                  value('settlements_due'),
                  Icons.schedule_outlined,
                  'kpi_settlements_due',
                ),
                _Kpi(
                  'تسويات مدفوعة',
                  value('settlements_paid'),
                  Icons.check_circle_outline,
                  'kpi_settlements_paid',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.history),
                title: const Text('آخر نشاط إداري'),
                subtitle: Text(
                  stats['last_admin_activity']?.toString() ?? 'لا يوجد بعد',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon, this.keyString, {this.suffix});

  final String label;
  final num value;
  final IconData icon;
  final String keyString;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Container(
        key: Key(keyString),
        width: 200,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 8),
            Text(
              '$value${suffix ?? ''}',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
            ),
            Text(label),
          ],
        ),
      ),
    );
  }
}
