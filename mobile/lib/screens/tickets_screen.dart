import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key});

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  bool _loading = true;
  String _filter = 'ALL';
  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _customers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiService.instance.getTickets(),
        ApiService.instance.getCustomers().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _tickets = results[0];
        _customers = results[1];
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

  Future<void> _showCreateTicket() async {
    final subjectCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int? customerId = _customers.isNotEmpty ? (_customers.first['id'] as num?)?.toInt() : null;
    String priority = 'HIGH';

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
                const Text('Lapor / Catat Gangguan Baru', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                if (_customers.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: customerId,
                    decoration: const InputDecoration(labelText: 'Pelanggan Terdampak'),
                    items: _customers
                        .map((c) => DropdownMenuItem<int>(
                              value: (c['id'] as num).toInt(),
                              child: Text('${c['name']} (${c['pppoe_username'] ?? '-'})'),
                            ))
                        .toList(),
                    onChanged: (v) => setModal(() => customerId = v),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(labelText: 'Judul Gangguan (Misal: LOS Merah / Kabel Putus)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Detail Keluhan / Lokasi'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: priority,
                  decoration: const InputDecoration(labelText: 'Prioritas'),
                  items: const [
                    DropdownMenuItem(value: 'LOW', child: Text('LOW - Rendah')),
                    DropdownMenuItem(value: 'MEDIUM', child: Text('MEDIUM - Normal')),
                    DropdownMenuItem(value: 'HIGH', child: Text('HIGH - Mendesak')),
                    DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL - Darurat')),
                  ],
                  onChanged: (v) => setModal(() => priority = v ?? 'HIGH'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    if (subjectCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    try {
                      await ApiService.instance.createTicket({
                        'customer_id': customerId,
                        'subject': subjectCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                        'priority': priority,
                      });
                      _toast('Tiket gangguan berhasil dibuat');
                      _load();
                    } catch (e) {
                      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
                    }
                  },
                  child: const Text('Simpan Laporan Gangguan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _updateStatus(Map<String, dynamic> t, String newStatus) async {
    try {
      await ApiService.instance.updateTicket({'id': t['id'], 'status': newStatus});
      _toast('Status diperbarui menjadi $newStatus');
      _load();
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Color _priorityColor(String p) {
    switch (p.toUpperCase()) {
      case 'CRITICAL':
        return AppColors.danger;
      case 'HIGH':
        return AppColors.warning;
      case 'MEDIUM':
        return AppColors.primary;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _tickets.where((t) {
      if (_filter == 'ALL') return true;
      return (t['status'] ?? 'OPEN').toString().toUpperCase() == _filter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perbaikan Gangguan'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateTicket,
        backgroundColor: AppColors.danger,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_alert_rounded),
        label: const Text('Lapor Gangguan'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: ['ALL', 'OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED']
                  .map((s) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s.replaceAll('_', ' ')),
                          selected: _filter == s,
                          selectedColor: AppColors.primary.withValues(alpha: 0.25),
                          onSelected: (_) => setState(() => _filter = s),
                        ),
                      ))
                  .toList(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: filtered.isEmpty
                        ? const Center(child: Text('Tidak ada laporan gangguan.'))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final t = filtered[idx];
                              final status = (t['status'] ?? 'OPEN').toString().toUpperCase();
                              final prio = (t['priority'] ?? 'MEDIUM').toString().toUpperCase();
                              final pColor = _priorityColor(prio);

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: pColor.withValues(alpha: 0.18),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(prio,
                                                style: TextStyle(color: pColor, fontSize: 10.5, fontWeight: FontWeight.w800)),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              t['subject']?.toString() ?? '-',
                                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                            ),
                                          ),
                                          Text(status,
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text('Pelanggan: ${t['customer_name'] ?? 'Umum'}',
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                      if ((t['description'] ?? '').toString().isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Text(t['description'].toString(),
                                              style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                        ),
                                      const Divider(height: 20),
                                      Row(
                                        children: [
                                          if (status == 'OPEN')
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                onPressed: () => _updateStatus(t, 'IN_PROGRESS'),
                                                icon: const Icon(Icons.engineering_rounded, size: 16),
                                                label: const Text('Kerjakan'),
                                              ),
                                            ),
                                          if (status == 'IN_PROGRESS')
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                                                onPressed: () => _updateStatus(t, 'RESOLVED'),
                                                icon: const Icon(Icons.check_circle_rounded, size: 16),
                                                label: const Text('Selesai'),
                                              ),
                                            ),
                                          if (status == 'OPEN' || status == 'IN_PROGRESS') const SizedBox(width: 8),
                                          OutlinedButton.icon(
                                            onPressed: () async {
                                              final phone = (t['customer_phone'] ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
                                              if (phone.isEmpty) return;
                                              final clean = phone.startsWith('0') ? '62${phone.substring(1)}' : phone;
                                              await launchUrl(Uri.parse('https://wa.me/$clean'),
                                                  mode: LaunchMode.externalApplication);
                                            },
                                            icon: const Icon(Icons.chat_rounded, size: 16, color: AppColors.success),
                                            label: const Text('WA'),
                                          ),
                                        ],
                                      ),
                                    ],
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
}
