import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/update_dialog.dart';
import 'pppoe_screen.dart';
import 'finance_screen.dart';
import 'tickets_screen.dart';
import 'ftth_map_screen.dart';
import 'fiber_calculator_screen.dart';
import 'cloud_sync_screen.dart';
import 'settings_screen.dart';
import 'about_screen.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int tabIndex) onSwitchTab;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const DashboardScreen({
    super.key,
    required this.onSwitchTab,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loading = true;
  String? _error;
  String _companyName = 'JARFI WIFI';
  Map<String, dynamic> _stats = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.instance.getDashboardStats(),
        ApiService.instance.getSettings().catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = results[0];
        final settings = results[1];
        if (settings['company_name'] != null && settings['company_name'].toString().isNotEmpty) {
          _companyName = settings['company_name'].toString();
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalCustomers = (_stats['totalCustomers'] as num?)?.toInt() ?? 0;
    final activePppoe = (_stats['activePppoe'] as num?)?.toInt() ?? 0;
    final expectedRevenue = (_stats['expectedRevenue'] as num?)?.toDouble() ?? 0;
    final unpaidTotal = (_stats['unpaidTotal'] as num?)?.toDouble() ?? 0;
    final unpaidCount = (_stats['unpaidCount'] as num?)?.toInt() ?? 0;
    final totalRx = (_stats['totalRx'] as num?)?.toDouble() ?? 0;
    final totalTx = (_stats['totalTx'] as num?)?.toDouble() ?? 0;
    final routerStats = List<Map<String, dynamic>>.from(_stats['routerStats'] ?? []);
    final onlineRouters = routerStats.where((r) => r['error'] == null).length;

    return Scaffold(
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadData,
        child: CustomScrollView(
          slivers: [
            // Gojek-style Top Green Header Bar
            SliverAppBar(
              pinned: true,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              toolbarHeight: 68,
              title: InkWell(
                onTap: () => widget.onSwitchTab(2),
                borderRadius: BorderRadius.circular(30),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search_rounded, color: Colors.black54, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Cari pelanggan, PPPoE, tagihan...',
                          style: const TextStyle(color: Colors.black45, fontSize: 13, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                IconButton(
                  onPressed: widget.onToggleTheme,
                  icon: CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    child: Icon(
                      widget.isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _push(const AboutScreen()),
                  icon: const CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.person_rounded, color: AppColors.primary, size: 20),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),

            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // GoPay-Style Hero Balance & Network Card with curved green backdrop
                  Stack(
                    children: [
                      Container(
                        height: 85,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF007A8C), Color(0xFF005B7F)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF005B7F).withValues(alpha: 0.3),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  // Left white mini-card (ala GoPay Saldo box)
                                  Expanded(
                                    flex: 5,
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: isDark ? AppColors.surfaceDark : Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              const Icon(Icons.account_balance_wallet_rounded,
                                                  color: AppColors.secondary, size: 15),
                                              const SizedBox(width: 5),
                                              Expanded(
                                                child: Text(
                                                  _companyName,
                                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            Formatters.rupiah(expectedRevenue),
                                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '$activePppoe Online • $onlineRouters/${routerStats.length} Router',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  // Right Quick Action Buttons (ala GoPay Bayar / TopUp / Eksplor)
                                  Expanded(
                                    flex: 4,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                                      children: [
                                        _goPayAction(Icons.point_of_sale_rounded, 'Kasir', () => widget.onSwitchTab(3)),
                                        _goPayAction(Icons.speed_rounded, 'Live', () => widget.onSwitchTab(1)),
                                        _goPayAction(Icons.cloud_sync_rounded, 'Sync', () => _push(const CloudSyncScreen())),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('↓ RX: ${Formatters.speed(totalRx)}',
                                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                    Text('↑ TX: ${Formatters.speed(totalTx)}',
                                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.wifi_off_rounded, color: AppColors.warning, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('Server offline: $_error', style: const TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Gojek-Style 8-Service Circular Icon Grid
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                    child: GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.85,
                      children: [
                        _gojekMenu('PPPoE CRUD', Icons.vpn_key_rounded, const Color(0xFF00AA13), () => _push(const PppoeScreen())),
                        _gojekMenu('Kasir WiFi', Icons.receipt_long_rounded, const Color(0xFF00AED6), () => widget.onSwitchTab(3)),
                        _gojekMenu('Keuangan', Icons.bar_chart_rounded, const Color(0xFF2563EB), () => _push(const FinanceScreen())),
                        _gojekMenu('Gangguan', Icons.build_rounded, const Color(0xFFEE2737), () => _push(const TicketsScreen())),
                        _gojekMenu('Peta FTTH', Icons.map_rounded, const Color(0xFF0D9488), () => _push(const FtthMapScreen())),
                        _gojekMenu('Redaman FO', Icons.calculate_rounded, const Color(0xFFF06400), () => _push(const FiberCalculatorScreen())),
                        _gojekMenu('Neon/Sheet', Icons.cloud_done_rounded, const Color(0xFF93328E), () => _push(const CloudSyncScreen())),
                        _gojekMenu('Pengaturan', Icons.settings_rounded, const Color(0xFF475569), () => _push(const SettingsScreen())),
                      ],
                    ),
                  ),

                  // Ringkasan Cepat (Gojek Promo-style Cards)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: _miniSummaryCard(
                            'Total Pelanggan',
                            '$totalCustomers Akun',
                            Icons.people_alt_rounded,
                            AppColors.primary,
                            () => widget.onSwitchTab(2),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _miniSummaryCard(
                            'Belum Bayar ($unpaidCount)',
                            Formatters.rupiah(unpaidTotal),
                            Icons.warning_amber_rounded,
                            AppColors.warning,
                            () => widget.onSwitchTab(3),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Grafik Ringkasan
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Statistik Operasional NOC',
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                TextButton(
                                  onPressed: () => _push(const FinanceScreen()),
                                  child: const Text('Lihat Laporan', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 160,
                              child: _loading
                                  ? const Center(child: CircularProgressIndicator())
                                  : BarChart(
                                      BarChartData(
                                        gridData: const FlGridData(show: false),
                                        borderData: FlBorderData(show: false),
                                        titlesData: FlTitlesData(
                                          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                          bottomTitles: AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: true,
                                              getTitlesWidget: (val, _) {
                                                const labels = ['Pelanggan', 'Online', 'Tunggakan', 'Router'];
                                                final idx = val.toInt();
                                                if (idx < 0 || idx >= labels.length) return const SizedBox();
                                                return Padding(
                                                  padding: const EdgeInsets.only(top: 6),
                                                  child: Text(labels[idx], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                        barGroups: [
                                          _bar(0, totalCustomers.toDouble(), AppColors.primary),
                                          _bar(1, activePppoe.toDouble(), AppColors.secondary),
                                          _bar(2, unpaidCount.toDouble(), AppColors.warning),
                                          _bar(3, onlineRouters.toDouble(), AppColors.purple),
                                        ],
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Banner Cek Update & Developer
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                    child: Card(
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.system_update_rounded, color: AppColors.primary),
                        ),
                        title: const Text('Cek Pembaruan Aplikasi', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                        subtitle: const Text('Supriyanto Abadi Jaya • 085655620979', style: TextStyle(fontSize: 12)),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => UpdateDialog.checkAndShow(context, showIfUpToDate: true),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  BarChartGroupData _bar(int x, double y, Color color) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: y <= 0 ? 0.5 : y,
          color: color,
          width: 26,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
        ),
      ],
    );
  }

  Widget _goPayAction(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: const Color(0xFF005B7F), size: 20),
          ),
          const SizedBox(height: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _gojekMenu(String label, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 21),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _miniSummaryCard(String title, String value, IconData icon, Color color, VoidCallback onTap) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: 0.14),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey), overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
