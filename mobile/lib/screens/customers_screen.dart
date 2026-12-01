import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class CustomersScreen extends StatefulWidget {
  final VoidCallback? onOpenCashier;

  const CustomersScreen({super.key, this.onOpenCashier});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  bool _loading = true;
  String _search = '';
  String _filter = 'ALL'; // ALL, ACTIVE, ISOLATED
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _routers = [];
  List<Map<String, dynamic>> _packages = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiService.instance.getCustomers(),
        ApiService.instance.getRouters().catchError((_) => <Map<String, dynamic>>[]),
        ApiService.instance.getPackages().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _customers = results[0];
        _routers = results[1];
        _packages = results[2];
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

  Future<void> _toggleIsolate(Map<String, dynamic> c) async {
    final isIsolated = (c['status'] ?? '').toString().toUpperCase() == 'ISOLATED';
    final action = isIsolated ? 'unisolate' : 'isolate';
    try {
      await ApiService.instance.toggleIsolateCustomer(
        customerId: (c['id'] as num).toInt(),
        action: action,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isIsolated ? 'Isolir dibuka untuk ${c['name']}' : '${c['name']} berhasil diisolir'),
          backgroundColor: AppColors.success,
        ),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppColors.danger),
      );
    }
  }

  Future<void> _openWhatsApp(String? phone, String name) async {
    if (phone == null || phone.trim().isEmpty || phone == '-') return;
    var clean = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('0')) clean = '62${clean.substring(1)}';
    final uri = Uri.parse('https://wa.me/$clean?text=${Uri.encodeComponent("Halo $name, info dari layanan internet WiFi kami.")}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _showAddCustomerDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController(text: '123456');
    final dueCtrl = TextEditingController(text: '10');
    int? routerId = _routers.isNotEmpty ? (_routers.first['id'] as num?)?.toInt() : null;
    int? packageId = _packages.isNotEmpty ? (_packages.first['id'] as num?)?.toInt() : null;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Tambah Pelanggan Baru', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama Lengkap')),
                const SizedBox(height: 10),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'No. WhatsApp / HP')),
                const SizedBox(height: 10),
                TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'PPPoE Username')),
                const SizedBox(height: 10),
                TextField(controller: passCtrl, decoration: const InputDecoration(labelText: 'PPPoE Password')),
                const SizedBox(height: 10),
                if (_routers.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: routerId,
                    decoration: const InputDecoration(labelText: 'Router MikroTik'),
                    items: _routers
                        .map((r) => DropdownMenuItem<int>(
                              value: (r['id'] as num).toInt(),
                              child: Text(r['name']?.toString() ?? 'Router'),
                            ))
                        .toList(),
                    onChanged: (v) => setModal(() => routerId = v),
                  ),
                const SizedBox(height: 10),
                if (_packages.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: packageId,
                    decoration: const InputDecoration(labelText: 'Paket Internet'),
                    items: _packages
                        .map((p) => DropdownMenuItem<int>(
                              value: (p['id'] as num).toInt(),
                              child: Text('${p['name']} (${Formatters.rupiah(num.tryParse(p['price'].toString()))})'),
                            ))
                        .toList(),
                    onChanged: (v) => setModal(() => packageId = v),
                  ),
                const SizedBox(height: 10),
                TextField(controller: dueCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Tanggal Jatuh Tempo (1-28)')),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty || userCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    try {
                      await ApiService.instance.createCustomer({
                        'name': nameCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'router_id': routerId,
                        'package_id': packageId,
                        'connection_type': 'PPPOE',
                        'pppoe_username': userCtrl.text.trim(),
                        'pppoe_password': passCtrl.text.trim(),
                        'due_date': int.tryParse(dueCtrl.text) ?? 10,
                      });
                      _load();
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppColors.danger),
                      );
                    }
                  },
                  child: const Text('Simpan & Sinkron ke MikroTik'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _customers.where((c) {
      final status = (c['status'] ?? 'ACTIVE').toString().toUpperCase();
      if (_filter != 'ALL' && status != _filter) return false;
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return (c['name'] ?? '').toString().toLowerCase().contains(q) ||
          (c['pppoe_username'] ?? '').toString().toLowerCase().contains(q) ||
          (c['phone'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Pelanggan (${filtered.length})'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddCustomerDialog,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Pelanggan'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              children: [
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'Cari nama, PPPoE, atau nomor HP...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _chip('Semua', 'ALL'),
                    const SizedBox(width: 8),
                    _chip('Aktif', 'ACTIVE'),
                    const SizedBox(width: 8),
                    _chip('Terisolir', 'ISOLATED'),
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
                        ? const Center(child: Text('Tidak ada data pelanggan.'))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) => _customerCard(filtered[idx]),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String value) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primary.withValues(alpha: 0.25),
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  Widget _customerCard(Map<String, dynamic> c) {
    final status = (c['status'] ?? 'ACTIVE').toString().toUpperCase();
    final isIsolated = status == 'ISOLATED';
    final statusColor = isIsolated ? AppColors.danger : AppColors.success;
    final rx = (c['rx'] as num?)?.toDouble();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [
            Theme.of(context).cardTheme.color ?? AppColors.cardDark,
            statusColor.withValues(alpha: 0.08),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: statusColor.withValues(alpha: 0.32)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: statusColor.withValues(alpha: 0.2),
                  child: Text(
                    (c['name'] ?? 'P').toString().substring(0, 1).toUpperCase(),
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.w900, fontSize: 18),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c['name']?.toString() ?? '-',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'PPPoE: ${c['pppoe_username'] ?? '-'} • ${c['package_name'] ?? 'Tanpa Paket'}',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.w800, fontSize: 10.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _tag(Icons.router_outlined, c['router_name']?.toString() ?? 'Router'),
                _tag(Icons.calendar_today_rounded, 'Jatuh Tempo Tgl ${c['due_date'] ?? 1}'),
                if (rx != null && rx != 0)
                  _tag(Icons.sensors_rounded, 'Rx ${rx.toStringAsFixed(1)} dBm',
                      color: rx < -26 ? AppColors.danger : AppColors.primary),
              ],
            ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openWhatsApp(c['phone']?.toString(), c['name']?.toString() ?? ''),
                    icon: const Icon(Icons.chat_rounded, size: 16, color: AppColors.success),
                    label: const Text('WA', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _toggleIsolate(c),
                    icon: Icon(isIsolated ? Icons.lock_open_rounded : Icons.block_rounded,
                        size: 16, color: isIsolated ? AppColors.success : AppColors.danger),
                    label: Text(isIsolated ? 'Buka' : 'Isolir', style: const TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: widget.onOpenCashier,
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10)),
                    icon: const Icon(Icons.payments_rounded, size: 16),
                    label: const Text('Bayar', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tag(IconData icon, String label, {Color? color}) {
    final c = color ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: c),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
