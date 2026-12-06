import 'package:flutter/material.dart';

import '../admin_data.dart';

/// إدارة الطلبات: عرض كل الطلبات مع الحالة والعميل والخدمة (قراءة تشغيلية).
class OrdersSection extends StatefulWidget {
  const OrdersSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<OrdersSection> createState() => _OrdersSectionState();
}

class _OrdersSectionState extends State<OrdersSection> {
  late Future<List<Map<String, dynamic>>> _orders;

  @override
  void initState() {
    super.initState();
    _orders = widget.source.listOrders();
  }

  Future<void> _refresh() async {
    setState(() {
      _orders = widget.source.listOrders();
    });
    await _orders;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _orders,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذر تحميل الطلبات'),
                FilledButton(
                  key: const Key('admin_orders_retry'),
                  onPressed: _refresh,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        final orders = snapshot.data ?? const <Map<String, dynamic>>[];
        if (orders.isEmpty) {
          return const Center(child: Text('لا توجد طلبات بعد'));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final order = orders[index];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(
                    order['description']?.toString() ?? 'طلب خدمة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    'الحالة: ${order['status']?.toString() ?? '—'} · '
                    'العميل: ${order['customer_id']?.toString() ?? '—'}',
                  ),
                  trailing: Text(
                    order['customer_total'] != null
                        ? '${order['customer_total']} د.ل'
                        : '',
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
