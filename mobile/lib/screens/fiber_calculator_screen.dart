import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SplitterSpec {
  final String label;
  final String category; // 'FBT' or 'PLC'
  final double tapLossDb; // Cabang kecil / port distribusi
  final double passLossDb; // Cabang besar / terus ke ODP berikutnya

  const SplitterSpec(this.label, this.category, this.tapLossDb, this.passLossDb);
}

class FiberCalculatorScreen extends StatefulWidget {
  const FiberCalculatorScreen({super.key});

  @override
  State<FiberCalculatorScreen> createState() => _FiberCalculatorScreenState();
}

class _FiberCalculatorScreenState extends State<FiberCalculatorScreen> {
  static const List<SplitterSpec> splitters = [
    SplitterSpec('Tanpa Splitter (0 dB)', 'NONE', 0.0, 0.0),
    // FBT Ratio Splitters
    SplitterSpec('FBT Rasio 5 : 95', 'FBT', 13.7, 0.32),
    SplitterSpec('FBT Rasio 10 : 90', 'FBT', 10.6, 0.58),
    SplitterSpec('FBT Rasio 15 : 85', 'FBT', 8.8, 0.85),
    SplitterSpec('FBT Rasio 20 : 80', 'FBT', 7.4, 1.15),
    SplitterSpec('FBT Rasio 25 : 75', 'FBT', 6.4, 1.45),
    SplitterSpec('FBT Rasio 30 : 70', 'FBT', 5.6, 1.75),
    SplitterSpec('FBT Rasio 35 : 65', 'FBT', 4.9, 2.10),
    SplitterSpec('FBT Rasio 40 : 60', 'FBT', 4.3, 2.45),
    SplitterSpec('FBT Rasio 45 : 55', 'FBT', 3.8, 2.85),
    SplitterSpec('FBT Rasio 50 : 50', 'FBT', 3.3, 3.30),
    // PLC Balanced Splitters
    SplitterSpec('PLC 1 : 2', 'PLC', 3.5, 3.5),
    SplitterSpec('PLC 1 : 4', 'PLC', 7.2, 7.2),
    SplitterSpec('PLC 1 : 8', 'PLC', 10.5, 10.5),
    SplitterSpec('PLC 1 : 16', 'PLC', 13.8, 13.8),
    SplitterSpec('PLC 1 : 32', 'PLC', 17.1, 17.1),
    SplitterSpec('PLC 1 : 64', 'PLC', 20.5, 20.5),
  ];

  final _txCtrl = TextEditingController(text: '7.0');
  final _distanceCtrl = TextEditingController(text: '1.5');
  final _spliceCtrl = TextEditingController(text: '2');
  final _connectorCtrl = TextEditingController(text: '2');

  double _wavelengthLossPerKm = 0.25; // 1490nm GPON/EPON downstream
  SplitterSpec _stage1 = splitters[2]; // FBT 10:90
  SplitterSpec _stage2 = splitters[13]; // PLC 1:8

  @override
  void dispose() {
    _txCtrl.dispose();
    _distanceCtrl.dispose();
    _spliceCtrl.dispose();
    _connectorCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final txPower = double.tryParse(_txCtrl.text) ?? 7.0;
    final km = double.tryParse(_distanceCtrl.text) ?? 0.0;
    final splices = int.tryParse(_spliceCtrl.text) ?? 0;
    final connectors = int.tryParse(_connectorCtrl.text) ?? 0;

    final cableLoss = km * _wavelengthLossPerKm;
    final spliceLoss = splices * 0.1;
    final connectorLoss = connectors * 0.25;
    final passiveLoss = cableLoss + spliceLoss + connectorLoss;

    // Cabang Distribusi / ODP (Tap Stage 1 + Stage 2)
    final totalLossTap = passiveLoss + _stage1.tapLossDb + _stage2.tapLossDb;
    final rxOnuTap = txPower - totalLossTap;

    // Cabang Lanjut / Backbone ke ODP Berikutnya (Pass-through Stage 1)
    final totalLossPass = passiveLoss + _stage1.passLossDb;
    final rxBackbonePass = txPower - totalLossPass;

    final statusInfo = _evaluateSignal(rxOnuTap);

    return Scaffold(
      appBar: AppBar(title: const Text('Kalkulator Redaman Fiber Optic')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Hasil Utama Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [statusInfo.color.withValues(alpha: 0.28), AppColors.cardDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: statusInfo.color.withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('ESTIMASI RX POWER ONU',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusInfo.color,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(statusInfo.label,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${rxOnuTap.toStringAsFixed(2)} dBm',
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: statusInfo.color),
                ),
                const SizedBox(height: 6),
                Text(
                  'Total Redaman Jalur ONU: -${totalLossTap.toStringAsFixed(2)} dB',
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                ),
                if (_stage1.category == 'FBT') ...[
                  const Divider(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Sisa Daya Cabang Lanjut (Pass-Through):', style: TextStyle(fontSize: 12)),
                      Text(
                        '${rxBackbonePass.toStringAsFixed(2)} dBm',
                        style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.primary, fontSize: 14),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Input Parameter
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Parameter Jalur FTTH', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _txCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          decoration: const InputDecoration(labelText: 'OLT Tx Power (dBm)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _distanceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Panjang Kabel (km)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<double>(
                    value: _wavelengthLossPerKm,
                    decoration: const InputDecoration(labelText: 'Panjang Gelombang (Redaman Kabel)'),
                    items: const [
                      DropdownMenuItem(value: 0.35, child: Text('1310 nm — 0.35 dB/km (Upstream)')),
                      DropdownMenuItem(value: 0.25, child: Text('1490 nm — 0.25 dB/km (GPON/EPON)')),
                      DropdownMenuItem(value: 0.22, child: Text('1550 nm — 0.22 dB/km (CATV/Long)')),
                    ],
                    onChanged: (v) => setState(() => _wavelengthLossPerKm = v ?? 0.25),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _spliceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Sambungan (0.1 dB)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _connectorCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Konektor (0.25 dB)'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<SplitterSpec>(
                    value: _stage1,
                    decoration: const InputDecoration(labelText: 'Splitter Stage 1 (Rasio FBT / ODC)'),
                    items: splitters
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text('${s.label} (${s.tapLossDb} / ${s.passLossDb} dB)'),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _stage1 = v ?? splitters.first),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<SplitterSpec>(
                    value: _stage2,
                    decoration: const InputDecoration(labelText: 'Splitter Stage 2 (ODP ke Pelanggan)'),
                    items: splitters
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text('${s.label} (${s.tapLossDb} dB)'),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _stage2 = v ?? splitters.first),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Rincian Redaman
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Rincian Budget Redaman', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 10),
                  _row('Redaman Kabel ($km km)', '-${cableLoss.toStringAsFixed(2)} dB'),
                  _row('Sambungan / Splice (${splices}x)', '-${spliceLoss.toStringAsFixed(2)} dB'),
                  _row('Konektor Adapter (${connectors}x)', '-${connectorLoss.toStringAsFixed(2)} dB'),
                  _row('Splitter Stage 1 (${_stage1.label})', '-${_stage1.tapLossDb.toStringAsFixed(2)} dB'),
                  _row('Splitter Stage 2 (${_stage2.label})', '-${_stage2.tapLossDb.toStringAsFixed(2)} dB'),
                  const Divider(),
                  _row('TOTAL REDAMAN', '-${totalLossTap.toStringAsFixed(2)} dB', bold: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  ({String label, Color color}) _evaluateSignal(double rx) {
    if (rx > -8.0) return (label: 'OVERLOAD (TERLALU KUAT)', color: AppColors.warning);
    if (rx >= -24.0) return (label: 'OPTIMAL / SANGAT BAGUS', color: AppColors.success);
    if (rx >= -27.0) return (label: 'WARNING / BATAS AMAN', color: AppColors.warning);
    return (label: 'KRITIS / LOS MERAH', color: AppColors.danger);
  }

  Widget _row(String k, String v, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(fontSize: 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          Text(v, style: TextStyle(fontSize: 12.5, fontWeight: bold ? FontWeight.w900 : FontWeight.w700, color: AppColors.primary)),
        ],
      ),
    );
  }
}
