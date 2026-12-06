import 'package:flutter/material.dart';

import '../admin_data.dart';

/// التسويات والمدفوعات: دفتر التسويات النقدية (تسجيل مقبوض برقم مرجعي) +
/// محافظ العاملين وطلبات السحب (اعتماد الصرف أو الرفض) — كما وثقت 19/10.
class PaymentsSection extends StatefulWidget {
  const PaymentsSection({super.key, required this.source});

  final AdminConsoleSource source;

  @override
  State<PaymentsSection> createState() => _PaymentsSectionState();
}

class _PaymentsSectionState extends State<PaymentsSection> {
  late Future<List<Map<String, dynamic>>> _settlements;
  late Future<List<Map<String, dynamic>>> _withdrawals;

  @override
  void initState() {
    super.initState();
    _settlements = widget.source.listSettlements();
    _withdrawals = widget.source.listWithdrawals(null);
  }

  Future<void> _refresh() async {
    setState(() {
      _settlements = widget.source.listSettlements();
      _withdrawals = widget.source.listWithdrawals(null);
    });
    await Future.wait([_settlements, _withdrawals]);
  }

  Future<void> _markPaid(Map<String, dynamic> settlement) async {
    final reference = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تسجيل التسوية كمقبوضة'),
        content: TextField(
          key: const Key('admin_settlement_reference_field'),
          controller: reference,
          decoration: const InputDecoration(labelText: 'رقم مرجعي (اختياري)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تسجيل'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.source.markSettlementPaid(
        settlement['id'].toString(),
        reference.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل التحصيل وقيده في المحفظة')),
      );
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تسجيل التحصيل، حاول مجدداً')),
        );
      }
    }
  }

  Future<void> _decideWithdrawal(
    Map<String, dynamic> withdrawal,
    bool pay,
  ) async {
    try {
      if (pay) {
        await widget.source.payWithdrawal(withdrawal['id'].toString(), null);
      } else {
        await widget.source.rejectWithdrawal(withdrawal['id'].toString(), null);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pay ? 'تم صرف السحب وتسجيله' : 'تم رفض السحب وتحرير الحجز',
          ),
        ),
      );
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
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'التسويات'),
              Tab(text: 'طلبات السحب'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                // التسويات النقدية.
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _settlements,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(child: Text('تعذر تحميل التسويات'));
                    }
                    final settlements =
                        snapshot.data ?? const <Map<String, dynamic>>[];
                    if (settlements.isEmpty) {
                      return const Center(child: Text('لا توجد تسويات'));
                    }
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: settlements.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final settlement = settlements[index];
                          final status =
                              settlement['status']?.toString() ?? 'due';
                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.payments_outlined),
                              title: Text(
                                'إجمالي ${settlement['gross_amount']} د.ل · '
                                'عمولة ${settlement['commission_amount']} · '
                                'صافي ${settlement['worker_net_amount']}',
                              ),
                              subtitle: Text(
                                status == 'paid'
                                    ? 'مقبوضة'
                                    : 'مستحقة — بانتظار تسجيل التحصيل',
                              ),
                              trailing: status == 'paid'
                                  ? const Icon(
                                      Icons.check_circle,
                                      color: Colors.green,
                                    )
                                  : FilledButton(
                                      key: Key('admin_mark_paid_$index'),
                                      onPressed: () => _markPaid(settlement),
                                      child: const Text('تسجيل تحصيل'),
                                    ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
                // طلبات السحب.
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _withdrawals,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('تعذر تحميل طلبات السحب'),
                      );
                    }
                    final withdrawals =
                        snapshot.data ?? const <Map<String, dynamic>>[];
                    if (withdrawals.isEmpty) {
                      return const Center(child: Text('لا توجد طلبات سحب'));
                    }
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: withdrawals.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final withdrawal = withdrawals[index];
                          final status =
                              withdrawal['status']?.toString() ?? 'pending';
                          final actionable =
                              status == 'pending' || status == 'approved';
                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.outbox_outlined),
                              title: Text(
                                '${withdrawal['amount']} د.ل · ${withdrawal['worker_id']}',
                              ),
                              subtitle: Text('الحالة: $status'),
                              trailing: actionable
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        FilledButton(
                                          key: Key(
                                            'admin_pay_withdrawal_$index',
                                          ),
                                          onPressed: () => _decideWithdrawal(
                                            withdrawal,
                                            true,
                                          ),
                                          child: const Text('صرف'),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          key: Key(
                                            'admin_reject_withdrawal_$index',
                                          ),
                                          onPressed: () => _decideWithdrawal(
                                            withdrawal,
                                            false,
                                          ),
                                          child: const Text('رفض'),
                                        ),
                                      ],
                                    )
                                  : null,
                            ),
                          );
                        },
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
