import 'package:flutter/material.dart';

import 'admin_data.dart';
import 'admin_sections/audit_section.dart';
import 'admin_sections/complaints_section.dart';
import 'admin_sections/customers_section.dart';
import 'admin_sections/orders_section.dart';
import 'admin_sections/payments_section.dart';
import 'admin_sections/services_section.dart';
import 'admin_sections/settings_section.dart';
import 'admin_sections/workers_section.dart';
import 'admin_sections/overview_section.dart';
import 'brand/sanad_mark.dart';

/// لوحة إدارة سند — مركز إدارة حقيقي بأقسام موثقة (19-23/10/2026):
/// نظرة عامة، العملاء، العاملون، الطلبات، الشكاوى، التسويات والمدفوعات،
/// الخدمات والمناطق، الإعدادات، سجل التدقيق.
class AdminConsolePage extends StatefulWidget {
  const AdminConsolePage({super.key, required this.source, this.onLogout});

  final AdminConsoleSource source;

  /// تسجيل خروج حقيقي: تأكيد ثم signOut ثم العودة لشاشة الدخول.
  final Future<void> Function()? onLogout;

  @override
  State<AdminConsolePage> createState() => _AdminConsolePageState();
}

class _AdminConsolePageState extends State<AdminConsolePage> {
  int _selected = 0;
  bool _loggingOut = false;

  static const _sections = [
    ('نظرة عامة', Icons.dashboard_outlined),
    ('العملاء', Icons.people_outline),
    ('العاملون', Icons.engineering_outlined),
    ('الطلبات', Icons.receipt_long_outlined),
    ('الشكاوى', Icons.report_outlined),
    ('التسويات والمدفوعات', Icons.payments_outlined),
    ('الخدمات والمناطق', Icons.home_work_outlined),
    ('الإعدادات', Icons.tune_outlined),
    ('سجل التدقيق', Icons.history_edu_outlined),
  ];

  Future<void> _confirmLogout() async {
    if (_loggingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        content: const Text('سيتم إنهاء جلسة الإدارة الحالية.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            key: const Key('admin_logout_confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _loggingOut = true);
    try {
      await widget.onLogout?.call();
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // شريط جانبي قابل للتمرير — لا يفيض مهما قصرت الشاشة.
    final navigation = SizedBox(
      width: 230,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                const SanadMark(size: 24),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'إدارة سند',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  key: const Key('admin_logout_button'),
                  tooltip: 'تسجيل الخروج',
                  onPressed: _loggingOut ? null : _confirmLogout,
                  icon: _loggingOut
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.logout),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: _sections.length,
              itemBuilder: (context, index) {
                final (label, icon) = _sections[index];
                final selected = index == _selected;
                return ListTile(
                  key: Key('admin_nav_$index'),
                  selected: selected,
                  leading: Icon(icon),
                  title: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => setState(() => _selected = index),
                );
              },
            ),
          ),
        ],
      ),
    );

    final body = switch (_selected) {
      0 => OverviewSection(source: widget.source),
      1 => CustomersSection(source: widget.source),
      2 => WorkersSection(source: widget.source),
      3 => OrdersSection(source: widget.source),
      4 => ComplaintsSection(source: widget.source),
      5 => PaymentsSection(source: widget.source),
      6 => ServicesSection(source: widget.source),
      7 => SettingsSection(source: widget.source),
      _ => AuditSection(source: widget.source),
    };

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Row(
          children: [
            navigation,
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: Theme.of(context).colorScheme.surfaceContainerLowest,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Text(
                        _sections[_selected].$1,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
