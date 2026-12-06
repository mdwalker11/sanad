import 'package:flutter/material.dart';

import '../admin_data.dart';

/// الخدمات والمناطق: تفعيل/تعطيل الخدمات + إضافة/تعديل مناطق التغطية.
class ServicesSection extends StatefulWidget {
  const ServicesSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<ServicesSection> createState() => _ServicesSectionState();
}

class _ServicesSectionState extends State<ServicesSection> {
  late Future<List<Map<String, dynamic>>> _services;
  late Future<List<Map<String, dynamic>>> _areas;

  @override
  void initState() {
    super.initState();
    _services = widget.source.listServices();
    _areas = widget.source.listServiceAreas();
  }

  Future<void> _refresh() async {
    setState(() {
      _services = widget.source.listServices();
      _areas = widget.source.listServiceAreas();
    });
    await Future.wait([_services, _areas]);
  }

  Future<void> _toggleService(Map<String, dynamic> service, bool active) async {
    try {
      await widget.source.setServiceActive(service['id'].toString(), active);
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذر تغيير حالة الخدمة')));
      }
    }
  }

  Future<void> _addArea() async {
    final name = TextEditingController();
    final municipality = TextEditingController(text: 'طرابلس');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إضافة منطقة تغطية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('admin_area_name_field'),
              controller: name,
              decoration: const InputDecoration(labelText: 'اسم المنطقة'),
            ),
            TextField(
              controller: municipality,
              decoration: const InputDecoration(labelText: 'البلدية'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      await widget.source.upsertServiceArea(
        nameAr: name.text,
        municipality: municipality.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تمت إضافة المنطقة')));
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذر إضافة المنطقة')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'الخدمات'),
              Tab(text: 'المناطق'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _services,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(child: Text('تعذر تحميل الخدمات'));
                    }
                    final services =
                        snapshot.data ?? const <Map<String, dynamic>>[];
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final service in services)
                            Card(
                              child: SwitchListTile(
                                key: Key(
                                  'admin_service_switch_${service['id']}',
                                ),
                                title: Text(
                                  service['name_ar']?.toString() ?? 'خدمة',
                                ),
                                value: service['is_active'] != false,
                                onChanged: (active) =>
                                    _toggleService(service, active),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _areas,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(child: Text('تعذر تحميل المناطق'));
                    }
                    final areas =
                        snapshot.data ?? const <Map<String, dynamic>>[];
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          FilledButton.icon(
                            key: const Key('admin_add_area_button'),
                            onPressed: _addArea,
                            icon: const Icon(Icons.add),
                            label: const Text('إضافة منطقة'),
                          ),
                          const SizedBox(height: 8),
                          for (final area in areas)
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.place_outlined),
                                title: Text(
                                  area['name_ar']?.toString() ?? 'منطقة',
                                ),
                                subtitle: Text(
                                  'التغطية: ${area['coverage_status']?.toString() ?? '—'}',
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
