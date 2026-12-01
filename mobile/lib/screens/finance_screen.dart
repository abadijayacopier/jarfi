import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  bool _loading = true;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _transactions = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ApiService.instance.getFinanceReport();
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from(res['summary'] ?? {});
        _transactions = List<Map<String, dynamic>>.from(res['data'] ?? []);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppColors.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalBilled = (_summary['total_billed'] as num?)?.toDouble() ?? 0;
    final totalPaid = (_summary['total_paid'] as num?)?.toDouble() ?? 0;
    final totalUnpaid = (_summary['total_unpaid'] as num?)?.toDouble() ?? 0;
    final paidPercent = totalBilled > 0 ? (totalPaid / totalBilled * 100) : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manajemen Laporan Keuangan'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      Expanded(child: _statBox('Pemasukan (Lunas)', Formatters.rupiah(totalPaid), AppColors.success)),
                      const SizedBox(width: 10),
                      Expanded(child: _statBox('Piutang (Belum)', Formatters.rupiah(totalUnpaid), AppColors.warning)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _statBox('Total Nilai Tagihan', Formatters.rupiah(totalBilled), AppColors.primary),
                  const SizedBox(height: 16),

                  // Pie Chart Rasio Pembayaran
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          SizedBox(
                            height: 140,
                            width: 140,
                            child: PieChart(
                              PieChartData(
                                centerSpaceRadius: 36,
                                sectionsSpace: 3,
                                sections: [
                                  PieChartSectionData(
                                    value: totalPaid <= 0 && totalUnpaid <= 0 ? 1 : totalPaid,
                                    color: AppColors.success,
                                    radius: 26,
                                    showTitle: false,
                                  ),
                                  PieChartSectionData(
                                    value: totalUnpaid,
                                    color: AppColors.warning,
                                    radius: 26,
                                    showTitle: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Rasio Pelunasan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                const SizedBox(height: 6),
                                Text(
                                  '${paidPercent.toStringAsFixed(1)}% Terbayar',
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.success),
                                ),
                                const SizedBox(height: 6),
                                Text('Total ${_transactions.length} catatan tagihan',
                                    style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),
                  const Text('Riwayat Transaksi Tagihan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 10),

                  if (_transactions.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Belum ada data transaksi keuangan.', textAlign: TextAlign.center),
                      ),
                    )
                  else
                    ..._transactions.map((t) {
                      final isPaid = (t['status'] ?? '').toString().toUpperCase() == 'PAID';
                      final amount = num.tryParse(t['amount'].toString()) ?? 0;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (isPaid ? AppColors.success : AppColors.warning).withValues(alpha: 0.16),
                            child: Icon(
                              isPaid ? Icons.arrow_downward_rounded : Icons.schedule_rounded,
                              color: isPaid ? AppColors.success : AppColors.warning,
                            ),
                          ),
                          title: Text(t['customer_name']?.toString() ?? '-', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('Periode: ${t['period'] ?? '-'} • ${isPaid ? "LUNAS" : "BELUM BAYAR"}'),
                          trailing: Text(
                            Formatters.rupiah(amount),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isPaid ? AppColors.success : AppColors.warning,
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }

  Widget _statBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}
