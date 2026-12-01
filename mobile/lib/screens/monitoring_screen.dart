import 'dart:async';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class MonitoringScreen extends StatefulWidget {
  const MonitoringScreen({super.key});

  @override
  State<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends State<MonitoringScreen> {
  Timer? _timer;
  bool _isLive = true;
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _routers = [];
  List<Map<String, dynamic>> _logs = [];
  int? _selectedRouterId;

  final List<double> _rxHistory = List.filled(15, 0.0, growable: true);
  final List<double> _txHistory = List.filled(15, 0.0, growable: true);

  @override
  void initState() {
    super.initState();
    _poll();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_isLive && mounted) _poll(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final stats = await ApiService.instance.getDashboardStats();
      final list = List<Map<String, dynamic>>.from(stats['routerStats'] ?? []);
      final totalRxMbps = ((stats['totalRx'] as num?)?.toDouble() ?? 0) / 1000000;
      final totalTxMbps = ((stats['totalTx'] as num?)?.toDouble() ?? 0) / 1000000;

      if (!mounted) return;
      setState(() {
        _routers = list;
        _error = null;
        _loading = false;
        _rxHistory.add(totalRxMbps);
        _txHistory.add(totalTxMbps);
        if (_rxHistory.length > 15) _rxHistory.removeAt(0);
        if (_txHistory.length > 15) _txHistory.removeAt(0);
        if (_selectedRouterId == null && list.isNotEmpty) {
          _selectedRouterId = (list.first['id'] as num?)?.toInt();
        }
      });

      if (_selectedRouterId != null) {
        final logs = await ApiService.instance.getMikrotikLogs(_selectedRouterId!).catchError((_) => <Map<String, dynamic>>[]);
        if (mounted) setState(() => _logs = logs.take(15).toList());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxY = [
      ..._rxHistory,
      ..._txHistory,
      1.0,
    ].reduce((a, b) => a > b ? a : b);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monitoring Live MikroTik'),
        actions: [
          IconButton(
            onPressed: () {
              setState(() => _isLive = !_isLive);
              if (_isLive) _poll(silent: true);
            },
            icon: Icon(_isLive ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
                color: _isLive ? AppColors.success : AppColors.warning),
            tooltip: _isLive ? 'Jeda Live Polling' : 'Lanjutkan Live Polling',
          ),
          IconButton(onPressed: () => _poll(), icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _poll(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.danger)),
              ),

            // Live Throughput Chart
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Live Traffic (Mbps)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                        Row(
                          children: [
                            _legendDot(AppColors.primary, 'RX ${_rxHistory.last.toStringAsFixed(1)}M'),
                            const SizedBox(width: 10),
                            _legendDot(AppColors.secondary, 'TX ${_txHistory.last.toStringAsFixed(1)}M'),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 180,
                      child: LineChart(
                        LineChartData(
                          minY: 0,
                          maxY: (maxY * 1.25).clamp(2.0, double.infinity),
                          gridData: const FlGridData(show: true, drawVerticalLine: false),
                          borderData: FlBorderData(show: false),
                          titlesData: const FlTitlesData(
                            topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          ),
                          lineBarsData: [
                            LineChartBarData(
                              isCurved: true,
                              color: AppColors.primary,
                              barWidth: 3,
                              dotData: const FlDotData(show: false),
                              belowBarData: BarAreaData(show: true, color: AppColors.primary.withValues(alpha: 0.15)),
                              spots: List.generate(_rxHistory.length, (i) => FlSpot(i.toDouble(), _rxHistory[i])),
                            ),
                            LineChartBarData(
                              isCurved: true,
                              color: AppColors.secondary,
                              barWidth: 2.5,
                              dotData: const FlDotData(show: false),
                              belowBarData: BarAreaData(show: true, color: AppColors.secondary.withValues(alpha: 0.1)),
                              spots: List.generate(_txHistory.length, (i) => FlSpot(i.toDouble(), _txHistory[i])),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            const Text('Status Router MikroTik', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 10),

            if (_loading && _routers.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else if (_routers.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Belum ada router terdaftar di server JARFI.', textAlign: TextAlign.center),
                ),
              )
            else
              ..._routers.map((r) {
                final isOnline = r['error'] == null;
                final cpu = int.tryParse(r['cpu']?.toString() ?? '0') ?? 0;
                final routerId = (r['id'] as num?)?.toInt();
                final isSelected = routerId == _selectedRouterId;

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: isSelected ? AppColors.primary : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      setState(() => _selectedRouterId = routerId);
                      _poll(silent: true);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.router_rounded, color: isOnline ? AppColors.success : AppColors.danger),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  r['name']?.toString() ?? 'Router',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: (isOnline ? AppColors.success : AppColors.danger).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  isOnline ? 'ONLINE' : 'OFFLINE',
                                  style: TextStyle(
                                    color: isOnline ? AppColors.success : AppColors.danger,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _metricCol('CPU', '$cpu%'),
                              _metricCol('PPPoE Aktif', '${r['activeUsers'] ?? 0}'),
                              _metricCol('RX', Formatters.speed(r['rxSpeed'] as num?)),
                              _metricCol('TX', Formatters.speed(r['txSpeed'] as num?)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: (cpu / 100).clamp(0.0, 1.0),
                            minHeight: 5,
                            borderRadius: BorderRadius.circular(6),
                            color: cpu > 80 ? AppColors.danger : (cpu > 55 ? AppColors.warning : AppColors.success),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Uptime: ${r['uptime'] ?? '-'}  •  RouterOS ${r['version'] ?? '-'}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),

            const SizedBox(height: 16),
            const Text('Log Sistem MikroTik (Terbaru)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _logs.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Belum ada log router yang ditarik.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                      )
                    : Column(
                        children: _logs.map((log) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  log['time']?.toString() ?? '',
                                  style: const TextStyle(fontSize: 10.5, color: AppColors.primary, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${log['topics'] ?? ''} — ${log['message'] ?? ''}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String text) {
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _metricCol(String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
        Text(val, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
      ],
    );
  }
}
