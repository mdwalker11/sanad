import 'package:flutter/material.dart';

import '../admin_data.dart';

/// مركز الإعدادات: العمولة (0-100) + أيام استحقاق التسوية + حجم الوسائط.
class SettingsSection extends StatefulWidget {
  const SettingsSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<SettingsSection> createState() => _SettingsSectionState();
}

class _SettingsSectionState extends State<SettingsSection> {
  late Future<Map<String, dynamic>> _settings;

  @override
  void initState() {
    super.initState();
    _settings = widget.source.loadSettings();
  }

  Future<void> _save(String key, num value) async {
    try {
      await widget.source.setSetting(key, value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الإعداد وتسجيله في السجل')),
      );
      setState(() {
        _settings = widget.source.loadSettings();
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حفظ الإعداد، حاول مجدداً')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _settings,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(child: Text('تعذر تحميل الإعدادات'));
        }
        final settings = snapshot.data ?? const <String, dynamic>{};
        final commission =
            (settings['default_commission_rate'] as num?)?.toDouble() ?? 20.0;
        final dueDays = (settings['settlement_due_days'] as num?)?.toInt() ?? 7;
        final maxMedia = (settings['max_media_size_mb'] as num?)?.toInt() ?? 10;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                title: const Text('نسبة العمولة'),
                subtitle: Text('$commission% — مقيدة بين 0 و100'),
                trailing: PopupMenuButton<String>(
                  key: const Key('admin_commission_menu'),
                  onSelected: (value) =>
                      _save('default_commission_rate', num.parse(value)),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: '10', child: Text('10%')),
                    PopupMenuItem(value: '15', child: Text('15%')),
                    PopupMenuItem(value: '20', child: Text('20%')),
                    PopupMenuItem(value: '25', child: Text('25%')),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                title: const Text('أيام استحقاق التسوية'),
                subtitle: Text('بعد $dueDays يوماً من إكمال الطلب'),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) =>
                      _save('settlement_due_days', num.parse(value)),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: '3', child: Text('3 أيام')),
                    PopupMenuItem(value: '7', child: Text('7 أيام')),
                    PopupMenuItem(value: '14', child: Text('14 يوماً')),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                title: const Text('أقصى حجم لوسائط الطلب'),
                subtitle: Text('$maxMedia MB'),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) =>
                      _save('max_media_size_mb', num.parse(value)),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: '5', child: Text('5 MB')),
                    PopupMenuItem(value: '10', child: Text('10 MB')),
                    PopupMenuItem(value: '20', child: Text('20 MB')),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
