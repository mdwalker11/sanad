import 'package:flutter/material.dart';

import 'worker_wallet.dart';

/// صفحة محفظة العامل: الأرصدة الثلاثية + طلب سحب + سجل السحوبات.
class WorkerWalletPage extends StatefulWidget {
  const WorkerWalletPage({
    super.key,
    required this.source,
    required this.workerId,
    this.title = 'محفظتي',
  });

  final WorkerWalletSource source;
  final String workerId;
  final String title;

  @override
  State<WorkerWalletPage> createState() => _WorkerWalletPageState();
}

class _WorkerWalletPageState extends State<WorkerWalletPage> {
  final _amount = TextEditingController();
  final _destination = TextEditingController();
  WorkerWallet? _wallet;
  List<WorkerWithdrawal>? _withdrawals;
  String? _error;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _destination.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        widget.source.loadWallet(widget.workerId),
        widget.source.loadWithdrawals(widget.workerId),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as WorkerWallet;
        _withdrawals = results[1] as List<WorkerWithdrawal>;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل المحفظة، تحقق من الاتصال');
      }
    }
  }

  Future<void> _requestWithdrawal() async {
    if (_requesting) return;
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = 'أدخل مبلغاً صحيحاً أكبر من صفر');
      return;
    }
    setState(() => _requesting = true);
    try {
      await widget.source.requestWithdrawal(
        workerId: widget.workerId,
        amount: amount,
        destinationHint: _destination.text.trim(),
      );
      if (!mounted) return;
      _amount.clear();
      _destination.clear();
      await _load();
    } on WorkerWalletException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.userMessage)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إرسال طلب السحب، حاول مجدداً')),
        );
      }
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = _wallet;
    final withdrawals = _withdrawals;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: _error != null && wallet == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('تعذر تحميل المحفظة، تحقق من الاتصال'),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('wallet_retry'),
                      onPressed: _load,
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              )
            : wallet == null
            ? const Center(
                key: Key('wallet_loading'),
                child: CircularProgressIndicator(),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _BalanceCard(wallet: wallet),
                    const SizedBox(height: 16),
                    Text(
                      'طلب سحب',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('wallet_amount'),
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'المبلغ (د.ل)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('wallet_destination'),
                      controller: _destination,
                      decoration: const InputDecoration(
                        labelText: 'وسيلة الاستلام (اختياري)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      key: const Key('wallet_submit'),
                      onPressed: _requesting ? null : _requestWithdrawal,
                      child: _requesting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('إرسال طلب السحب'),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'سجل السحوبات',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (withdrawals == null)
                      const Center(child: CircularProgressIndicator())
                    else if (withdrawals.isEmpty)
                      const Text('لا توجد طلبات سحب بعد')
                    else
                      ...withdrawals.map(
                        (w) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.outbox_outlined),
                            title: Text('${w.amount.toStringAsFixed(2)} د.ل'),
                            subtitle: Text(w.statusLabel),
                            trailing: w.requestedAt == null
                                ? null
                                : Text(
                                    '${w.requestedAt!.day}/${w.requestedAt!.month}',
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.wallet});

  final WorkerWallet wallet;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${wallet.available.toStringAsFixed(2)} د.ل',
              key: const Key('wallet_available'),
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900),
              textAlign: TextAlign.center,
            ),
            const Text('الرصيد المتاح', textAlign: TextAlign.center),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _figure('محجوز', wallet.held, 'wallet_held'),
                _figure('أرباح كلية', wallet.lifetimeEarned, 'wallet_earned'),
                _figure('مصروف', wallet.lifetimePaid, 'wallet_paid'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _figure(String label, double value, String key) {
    return Column(
      children: [
        Text(
          value.toStringAsFixed(2),
          key: Key(key),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
