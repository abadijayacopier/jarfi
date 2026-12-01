import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  bool _loading = true;
  bool _saving = false;

  final _serverCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _paymentInfoCtrl = TextEditingController();
  bool _autoIsolate = true;

  List<Map<String, dynamic>> _logs = [];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _serverCtrl.text = ApiService.instance.baseUrl;
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _serverCtrl.dispose();
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _paymentInfoCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiService.instance.getSettings(),
        ApiService.instance.getActivityLogs(),
      ]);
      if (!mounted) return;
      final s = results[0] as Map<String, dynamic>;
      setState(() {
        _nameCtrl.text = s['company_name']?.toString() ?? 'JARFI WIFI';
        _addressCtrl.text = s['company_address']?.toString() ?? '';
        _phoneCtrl.text = s['company_whatsapp']?.toString() ?? '';
        _emailCtrl.text = s['company_email']?.toString() ?? '';
        _paymentInfoCtrl.text = s['payment_info']?.toString() ?? '';
        _autoIsolate = (s['auto_isolate']?.toString() ?? '1') == '1';
        _logs = results[1] as List<Map<String, dynamic>>;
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

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ApiService.instance.setBaseUrl(_serverCtrl.text);
      await ApiService.instance.saveSettings({
        'company_name': _nameCtrl.text.trim(),
        'company_address': _addressCtrl.text.trim(),
        'company_whatsapp': _phoneCtrl.text.trim(),
        'company_email': _emailCtrl.text.trim(),
        'payment_info': _paymentInfoCtrl.text.trim(),
        'auto_isolate': _autoIsolate ? '1' : '0',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pengaturan berhasil disimpan!'), backgroundColor: AppColors.success),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan & Log Aktivitas'),
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(icon: Icon(Icons.tune_rounded), text: 'Identitas & Info'),
            Tab(icon: Icon(Icons.history_rounded), text: 'Log Aktivitas'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text('Koneksi Server JARFI', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _serverCtrl,
                      decoration: const InputDecoration(
                        labelText: 'URL / IP Server Backend',
                        hintText: 'http://192.168.1.100:3000',
                        prefixIcon: Icon(Icons.dns_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _saving
                          ? null
                          : () async {
                              try {
                                await ApiService.instance.setBaseUrl(_serverCtrl.text);
                                final res = await ApiService.instance.syncDatabase();
                                final tables = (res['tables_synced'] as List?)?.length ?? 0;
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Database & API Sinkron! ($tables tabel siap untuk Android)'),
                                    backgroundColor: AppColors.success,
                                  ),
                                );
                                _load();
                              } catch (e) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(e.toString().replaceFirst('Exception: ', '')),
                                    backgroundColor: AppColors.danger,
                                  ),
                                );
                              }
                            },
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Cek Koneksi & Sinkronkan Database Server'),
                    ),
                    const SizedBox(height: 18),
                    const Text('Profil Usaha WiFi / ISP', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(labelText: 'Nama WiFi / Brand ISP', prefixIcon: Icon(Icons.wifi_rounded)),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _addressCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Alamat Usaha', prefixIcon: Icon(Icons.location_on_outlined)),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Nomor HP / WhatsApp CS', prefixIcon: Icon(Icons.phone_outlined)),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email Layanan', prefixIcon: Icon(Icons.email_outlined)),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _paymentInfoCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Informasi Pembayaran (Rekening / DANA / QRIS)',
                        hintText: 'Contoh: BCA 1234567890 a/n Supriyanto | DANA 085655620979',
                        prefixIcon: Icon(Icons.account_balance_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Card(
                      child: SwitchListTile(
                        title: const Text('Auto-Isolir Jatuh Tempo', style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Otomatis isolir pelanggan yang menunggak'),
                        value: _autoIsolate,
                        activeColor: AppColors.primary,
                        onChanged: (v) => setState(() => _autoIsolate = v),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.save_rounded),
                      label: Text(_saving ? 'Menyimpan...' : 'Simpan Pengaturan'),
                    ),
                  ],
                ),
          RefreshIndicator(
            onRefresh: _load,
            child: _logs.isEmpty
                ? const Center(child: Text('Belum ada catatan log aktivitas.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _logs.length,
                    itemBuilder: (_, idx) {
                      final log = _logs[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: AppColors.secondary,
                            child: Icon(Icons.bolt_rounded, color: Colors.white, size: 18),
                          ),
                          title: Text(
                            log['action']?.toString() ?? log['title']?.toString() ?? 'Aktivitas',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          subtitle: Text(
                            '${log['details'] ?? log['description'] ?? '-'}\n${Formatters.dateShort(log['created_at']?.toString())}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
