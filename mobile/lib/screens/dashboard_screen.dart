import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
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
  String _companyName = 'JARFI NOC';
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
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [AppColors.primary, AppColors.secondary]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.router_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_companyName, overflow: TextOverflow.ellipsis),
                  Text(
                    'Router Online: $onlineRouters/${routerStats.length} • ${ApiService.instance.userName ?? "Admin"}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: widget.onToggleTheme,
            icon: Icon(widget.isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
            tooltip: 'Ganti Tema',
          ),
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat Ulang',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_off_rounded, color: AppColors.warning),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Server belum terhubung: $_error',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),

            // Hero Traffic Banner
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0E7490), Color(0xFF4338CA)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'LIVE NETWORK THROUGHPUT',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$activePppoe PPPoE Online',
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _trafficPill('Download (RX)', Formatters.speed(totalRx), Icons.south_rounded),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _trafficPill('Upload (TX)', Formatters.speed(totalTx), Icons.north_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // KPI Grid 2x2
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.55,
              children: [
                _kpiCard('Total Pelanggan', '$totalCustomers', Icons.people_rounded, AppColors.primary,
                    onTap: () => widget.onSwitchTab(2)),
                _kpiCard('Est. Pendapatan', Formatters.rupiah(expectedRevenue), Icons.account_balance_wallet_rounded,
                    AppColors.success,
                    onTap: () => _push(const FinanceScreen())),
                _kpiCard('Tagihan Belum Bayar', '$unpaidCount Inv', Icons.receipt_long_rounded, AppColors.warning,
                    subtitle: Formatters.rupiah(unpaidTotal), onTap: () => widget.onSwitchTab(3)),
                _kpiCard('Router MikroTik', '$onlineRouters / ${routerStats.length}', Icons.dns_rounded, AppColors.secondary,
                    subtitle: 'Online', onTap: () => widget.onSwitchTab(1)),
              ],
            ),

            const SizedBox(height: 20),

            // Menu Cepat Grid (Semua Fitur Utama)
            const Text('Menu Cepat NOC', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 10,
              childAspectRatio: 0.86,
              children: [
                _quickMenu('PPPoE CRUD', Icons.vpn_key_rounded, AppColors.primary, () => _push(const PppoeScreen())),
                _quickMenu('Kasir WiFi', Icons.point_of_sale_rounded, AppColors.success, () => widget.onSwitchTab(3)),
                _quickMenu('Keuangan', Icons.bar_chart_rounded, AppColors.secondary, () => _push(const FinanceScreen())),
                _quickMenu('Gangguan', Icons.build_circle_rounded, AppColors.danger, () => _push(const TicketsScreen())),
                _quickMenu('Peta FTTH', Icons.map_rounded, const Color(0xFF14B8A6), () => _push(const FtthMapScreen())),
                _quickMenu('Redaman FO', Icons.calculate_rounded, AppColors.warning, () => _push(const FiberCalculatorScreen())),
                _quickMenu('Neon/Sheet', Icons.cloud_sync_rounded, AppColors.purple, () => _push(const CloudSyncScreen())),
                _quickMenu('Pengaturan', Icons.settings_rounded, Colors.blueGrey, () => _push(const SettingsScreen())),
              ],
            ),

            const SizedBox(height: 20),

            // Grafik Ringkasan Keuangan & Pelanggan
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Grafik Status Billing & Koneksi',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                        TextButton(
                          onPressed: () => _push(const FinanceScreen()),
                          child: const Text('Detail'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 170,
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
                                          child: Text(labels[idx], style: const TextStyle(fontSize: 11)),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                barGroups: [
                                  _bar(0, totalCustomers.toDouble(), AppColors.primary),
                                  _bar(1, activePppoe.toDouble(), AppColors.success),
                                  _bar(2, unpaidCount.toDouble(), AppColors.warning),
                                  _bar(3, onlineRouters.toDouble(), AppColors.secondary),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Banner Tentang Aplikasi
            Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.primary,
                  child: Icon(Icons.info_outline_rounded, color: Colors.white),
                ),
                title: const Text('Tentang Aplikasi & Developer', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: const Text('Supriyanto Abadi Jaya • 085655620979', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _push(const AboutScreen()),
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
          width: 28,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        ),
      ],
    );
  }

  Widget _trafficPill(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                Text(
                  value,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color, {String? subtitle, VoidCallback? onTap}) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(title, style: const TextStyle(fontSize: 11.5, color: Colors.grey), overflow: TextOverflow.ellipsis),
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 16),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
                  if (subtitle != null)
                    Text(subtitle, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickMenu(String label, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: color, size: 25),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
