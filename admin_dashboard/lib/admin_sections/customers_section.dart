import 'package:flutter/material.dart';

import '../admin_data.dart';

/// إدارة العملاء: القائمة (الأدوار مدمجة) + تعديل الاسم/الهاتف +
/// تفعيل/تعليق/حظر الحساب — كلها عبر RPC مدققة.
class CustomersSection extends StatefulWidget {
  const CustomersSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<CustomersSection> createState() => _CustomersSectionState();
}

class _CustomersSectionState extends State<CustomersSection> {
  late Future<List<Map<String, dynamic>>> _users;

  @override
  void initState() {
    super.initState();
    _users = widget.source.listUsers();
  }

  Future<void> _refresh() async {
    setState(() {
      _users = widget.source.listUsers();
    });
    await _users;
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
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

  Future<void> _editProfile(Map<String, dynamic> user) async {
    final name = TextEditingController(
      text: user['full_name']?.toString() ?? '',
    );
    final phone = TextEditingController(text: user['phone']?.toString() ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعديل بيانات المستخدم'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('admin_user_name_field'),
              controller: name,
              decoration: const InputDecoration(labelText: 'الاسم'),
            ),
            TextField(
              key: const Key('admin_user_phone_field'),
              controller: phone,
              decoration: const InputDecoration(labelText: 'الهاتف'),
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
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final roles = user['roles']?.toString() ?? '';
    await _run(() {
      if (roles.contains('worker') && !roles.contains('customer')) {
        return widget.source.updateWorkerProfile(
          user['user_id'].toString(),
          name.text,
          phone.text,
        );
      }
      return widget.source.updateCustomerProfile(
        user['user_id'].toString(),
        name.text,
        phone.text,
      );
    });
  }

  Future<void> _setStatus(Map<String, dynamic> user, String status) async {
    await _run(
      () => widget.source.setAccountStatus(user['user_id'].toString(), status),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _users,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذر تحميل المستخدمين'),
                FilledButton(
                  key: const Key('admin_users_retry'),
                  onPressed: _refresh,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        final users = snapshot.data ?? const <Map<String, dynamic>>[];
        if (users.isEmpty) {
          return const Center(child: Text('لا يوجد مستخدمون بعد'));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: users.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final user = users[index];
              return Card(
                child: ListTile(
                  onLongPress: () => _editProfile(user),
                  leading: CircleAvatar(
                    child: Text(
                      user['full_name']?.toString().isNotEmpty == true
                          ? user['full_name'].toString().characters.first
                          : '؟',
                    ),
                  ),
                  title: Text(user['full_name']?.toString() ?? 'بدون اسم'),
                  subtitle: Text(
                    '${user['phone']?.toString() ?? '—'} · ${user['roles'] ?? '—'}',
                  ),
                  trailing: PopupMenuButton<String>(
                    key: Key('admin_user_menu_$index'),
                    onSelected: (value) async {
                      if (value == 'edit') {
                        await _editProfile(user);
                      } else {
                        await _setStatus(user, value);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('تعديل البيانات'),
                      ),
                      const PopupMenuItem(
                        value: 'active',
                        child: Text('تفعيل الحساب'),
                      ),
                      const PopupMenuItem(
                        value: 'suspended',
                        child: Text('تعليق الحساب'),
                      ),
                      const PopupMenuItem(
                        value: 'banned',
                        child: Text('حظر الحساب'),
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
