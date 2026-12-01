import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../services/api_service.dart';
import '../services/bluetooth_printer_service.dart';
import '../theme/app_theme.dart';

class CashierScreen extends StatefulWidget {
  const CashierScreen({super.key});

  @override
  State<CashierScreen> createState() => _CashierScreenState();
}

class _CashierScreenState extends State<CashierScreen> {
  bool _loading = true;
  String _search = '';
  String _filter = 'UNPAID'; // UNPAID, PAID, ALL
  List<Map<String, dynamic>> _invoices = [];
  Map<String, dynamic> _settings = {};
  bool _printerConnected = false;

  @override
  void initState() {
    super.initState();
    _load();
    _checkPrinter();
  }

  Future<void> _checkPrinter() async {
    final ok = await BluetoothPrinterService.instance.isConnected();
    if (mounted) setState(() => _printerConnected = ok);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiService.instance.getInvoices(),
        ApiService.instance.getSettings().catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      setState(() {
        _invoices = results[0] as List<Map<String, dynamic>>;
        _settings = results[1] as Map<String, dynamic>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  void _toast(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: isError ? AppColors.danger : AppColors.success),
    );
  }

  Future<void> _showBluetoothPrinterSheet() async {
    List<BluetoothInfo> devices = [];
    String? err;
    try {
      devices = await BluetoothPrinterService.instance.getPairedPrinters();
    } catch (e) {
      err = e.toString().replaceFirst('Exception: ', '');
    }

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bluetooth_connected_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text('Pilih Printer Thermal Bluetooth', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 12),
            if (err != null)
              Text(err, style: const TextStyle(color: AppColors.danger))
            else if (devices.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('Tidak ada perangkat Bluetooth yang dipasangkan (paired). Silakan pairing printer di Pengaturan Android terlebih dahulu.'),
              )
            else
              ...devices.map((d) => ListTile(
                    leading: const Icon(Icons.print_rounded, color: AppColors.primary),
                    title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(d.macAdress),
                    trailing: BluetoothPrinterService.instance.connectedMac == d.macAdress
                        ? const Chip(label: Text('Terhubung', style: TextStyle(fontSize: 11)))
                        : ElevatedButton(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              final ok = await BluetoothPrinterService.instance.connect(d.macAdress, d.name);
                              if (!mounted) return;
                              setState(() => _printerConnected = ok);
                              _toast(ok ? 'Terhubung ke ${d.name}' : 'Gagal menghubungkan ke ${d.name}', isError: !ok);
                            },
                            child: const Text('Hubungkan'),
                          ),
                  )),
          ],
        ),
      ),
    );
  }

  Future<void> _showPayDialog(Map<String, dynamic> inv) async {
    final amount = num.tryParse(inv['amount'].toString()) ?? 0;
    final cashCtrl = TextEditingController(text: amount.toInt().toString());
    String method = 'TUNAI';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final cashVal = num.tryParse(cashCtrl.text) ?? 0;
          final change = (cashVal - amount).clamp(0, double.infinity);

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Proses Pembayaran Kasir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${inv['customer_name']} (${inv['pppoe_username']})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      const SizedBox(height: 4),
                      Text('Periode: ${inv['billing_month']}  •  Tagihan: ${Formatters.rupiah(amount)}',
                          style: const TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: method,
                  decoration: const InputDecoration(labelText: 'Metode Pembayaran'),
                  items: const [
                    DropdownMenuItem(value: 'TUNAI', child: Text('Tunai / Cash')),
                    DropdownMenuItem(value: 'TRANSFER', child: Text('Transfer Bank')),
                    DropdownMenuItem(value: 'QRIS', child: Text('QRIS / E-Wallet')),
                  ],
                  onChanged: (v) => setModal(() => method = v ?? 'TUNAI'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: cashCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Uang Diterima (Rp)'),
                  onChanged: (_) => setModal(() {}),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Kembalian:', style: TextStyle(fontWeight: FontWeight.w700)),
                    Text(Formatters.rupiah(change),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.success)),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    try {
                      final res = await ApiService.instance.payInvoice(
                        invoiceId: (inv['id'] as num).toInt(),
                        paymentMethod: method,
                      );
                      final receipt = Map<String, dynamic>.from(res['receipt'] ?? {});
                      final reconnected = res['reconnected'] == true;
                      if (!mounted) return;
                      _toast(reconnected
                          ? 'Pembayaran LUNAS & isolir PPPoE otomatis dibuka!'
                          : 'Pembayaran berhasil dicatat LUNAS!');
                      _load();
                      _showReceiptPreview(receipt, cashPaid: cashVal);
                    } catch (e) {
                      if (!mounted) return;
                      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
                    }
                  },
                  icon: const Icon(Icons.check_circle_rounded),
                  label: const Text('Bayar Lunas & Buka Isolir'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _printReceipt(Map<String, dynamic> r, {num? cashPaid}) async {
    try {
      final amount = num.tryParse(r['amount'].toString()) ?? 0;
      await BluetoothPrinterService.instance.printWifiReceipt(
        wifiName: _settings['company_name']?.toString() ?? 'JARFI WIFI',
        address: _settings['company_address']?.toString() ?? '',
        phone: _settings['company_whatsapp']?.toString() ?? '',
        paymentInfo: _settings['payment_info']?.toString() ?? '',
        invoiceNo: (r['invoice_id'] ?? r['id'] ?? '-').toString(),
        customerName: (r['customer_name'] ?? '-').toString(),
        pppoeUsername: (r['pppoe_username'] ?? '-').toString(),
        packageName: (r['package_name'] ?? 'Internet WiFi').toString(),
        billingMonth: (r['billing_month'] ?? '-').toString(),
        amount: amount,
        cashPaid: cashPaid ?? amount,
        paymentMethod: (r['payment_method'] ?? 'TUNAI').toString(),
        cashierName: (r['cashier_name'] ?? ApiService.instance.userName ?? 'Admin').toString(),
      );
      if (!mounted) return;
      _toast('Struk berhasil dicetak ke Printer Bluetooth!');
    } catch (e) {
      if (!mounted) return;
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _showReceiptPreview(Map<String, dynamic> r, {num? cashPaid}) async {
    final amount = num.tryParse(r['amount'].toString()) ?? 0;
    final paid = cashPaid ?? amount;
    final change = (paid - amount).clamp(0, double.infinity);

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Struk Pembayaran WiFi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Text(
                (_settings['company_name'] ?? 'JARFI WIFI').toString().toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ),
            const Divider(),
            _kv('Invoice', '#${r['invoice_id'] ?? r['id']}'),
            _kv('Pelanggan', '${r['customer_name']}'),
            _kv('PPPoE', '${r['pppoe_username']}'),
            _kv('Periode', '${r['billing_month']}'),
            _kv('Tagihan', Formatters.rupiah(amount)),
            _kv('Dibayar', Formatters.rupiah(paid)),
            _kv('Kembali', Formatters.rupiah(change)),
            const Divider(),
            const Center(
              child: Text('STATUS: LUNAS', style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.success)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _printReceipt(r, cashPaid: paid);
            },
            icon: const Icon(Icons.print_rounded, size: 18),
            label: const Text('Cetak Bluetooth'),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
          Text(v, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _invoices.where((inv) {
      final st = (inv['status'] ?? 'UNPAID').toString().toUpperCase();
      if (_filter != 'ALL' && st != _filter) return false;
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return (inv['customer_name'] ?? '').toString().toLowerCase().contains(q) ||
          (inv['pppoe_username'] ?? '').toString().toLowerCase().contains(q) ||
          (inv['billing_month'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasir WiFi & Bluetooth'),
        actions: [
          IconButton(
            onPressed: _showBluetoothPrinterSheet,
            icon: Icon(
              Icons.bluetooth_connected_rounded,
              color: _printerConnected ? AppColors.success : AppColors.warning,
            ),
            tooltip: 'Hubungkan Printer Bluetooth',
          ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              children: [
                InkWell(
                  onTap: _showBluetoothPrinterSheet,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: (_printerConnected ? AppColors.success : AppColors.warning).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.print_rounded,
                            color: _printerConnected ? AppColors.success : AppColors.warning, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _printerConnected
                                ? 'Printer Terhubung: ${BluetoothPrinterService.instance.connectedName ?? "Thermal 58mm"}'
                                : 'Printer Bluetooth belum terhubung (Tap untuk pilih)',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'Cari pelanggan, PPPoE, atau bulan (YYYY-MM)...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _chip('Belum Bayar', 'UNPAID'),
                    const SizedBox(width: 8),
                    _chip('Lunas', 'PAID'),
                    const SizedBox(width: 8),
                    _chip('Semua', 'ALL'),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: filtered.isEmpty
                        ? const Center(child: Text('Tidak ada tagihan pada filter ini.'))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final inv = filtered[idx];
                              final paid = (inv['status'] ?? '').toString().toUpperCase() == 'PAID';
                              final amount = num.tryParse(inv['amount'].toString()) ?? 0;

                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.all(14),
                                  title: Text(
                                    inv['customer_name']?.toString() ?? '-',
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('PPPoE: ${inv['pppoe_username']} • ${inv['billing_month']}'),
                                      const SizedBox(height: 4),
                                      Text(
                                        Formatters.rupiah(amount),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 15,
                                          color: paid ? AppColors.success : AppColors.warning,
                                        ),
                                      ),
                                    ],
                                  ),
                                  trailing: paid
                                      ? OutlinedButton.icon(
                                          onPressed: () => _showReceiptPreview(inv),
                                          icon: const Icon(Icons.print_rounded, size: 16),
                                          label: const Text('Struk'),
                                        )
                                      : ElevatedButton(
                                          onPressed: () => _showPayDialog(inv),
                                          child: const Text('Bayar'),
                                        ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String val) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == val,
      selectedColor: AppColors.primary.withValues(alpha: 0.25),
      onSelected: (_) => setState(() => _filter = val),
    );
  }
}
