import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class PppoeScreen extends StatefulWidget {
  const PppoeScreen({super.key});

  @override
  State<PppoeScreen> createState() => _PppoeScreenState();
}

class _PppoeScreenState extends State<PppoeScreen> {
  bool _loading = true;
  String _search = '';
  List<Map<String, dynamic>> _routers = [];
  int? _selectedRouterId;
  List<Map<String, dynamic>> _secrets = [];
  List<Map<String, dynamic>> _profiles = [];

  @override
  void initState() {
    super.initState();
    _initRouters();
  }

  Future<void> _initRouters() async {
    setState(() => _loading = true);
    try {
      final routers = await ApiService.instance.getRouters();
      if (!mounted) return;
      setState(() {
        _routers = routers;
        if (routers.isNotEmpty) {
          _selectedRouterId = (routers.first['id'] as num).toInt();
        }
      });
      if (_selectedRouterId != null) {
        await _loadPppoe();
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _loadPppoe() async {
    if (_selectedRouterId == null) return;
    setState(() => _loading = true);
    try {
      final res = await ApiService.instance.getPppoeUsers(_selectedRouterId!);
      if (!mounted) return;
      setState(() {
        _secrets = List<Map<String, dynamic>>.from(res['secrets'] ?? []);
        _profiles = List<Map<String, dynamic>>.from(res['profiles'] ?? []);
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

  Future<void> _showForm({Map<String, dynamic>? existing}) async {
    if (_selectedRouterId == null) return;
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final passCtrl = TextEditingController(text: existing?['password']?.toString() ?? '');
    final commentCtrl = TextEditingController(text: existing?['comment']?.toString() ?? '');
    final profileNames = _profiles.map((p) => p['name'].toString()).toList();
    String selectedProfile = existing?['profile']?.toString() ??
        (profileNames.isNotEmpty ? profileNames.first : 'default');
    if (!profileNames.contains(selectedProfile)) profileNames.insert(0, selectedProfile);
    bool disabled = existing?['disabled'] == true;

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
                Text(
                  isEdit ? 'Edit User PPPoE MikroTik' : 'Tambah User PPPoE MikroTik',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  enabled: !isEdit,
                  decoration: const InputDecoration(labelText: 'Username PPPoE'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(labelText: 'Password PPPoE'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: selectedProfile,
                  decoration: const InputDecoration(labelText: 'Profile / Paket MikroTik'),
                  items: profileNames.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                  onChanged: (v) => setModal(() => selectedProfile = v ?? 'default'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: commentCtrl,
                  decoration: const InputDecoration(labelText: 'Komentar / Nama Pelanggan'),
                ),
                if (isEdit)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Nonaktifkan (Disable) Secret'),
                    value: disabled,
                    onChanged: (v) => setModal(() => disabled = v),
                  ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    try {
                      if (isEdit) {
                        await ApiService.instance.updatePppoeUser({
                          'router_id': _selectedRouterId,
                          'name': nameCtrl.text.trim(),
                          'password': passCtrl.text.trim(),
                          'profile': selectedProfile,
                          'comment': commentCtrl.text.trim(),
                          'disabled': disabled,
                          'kick_active': true,
                        });
                        _toast('User PPPoE berhasil diperbarui');
                      } else {
                        await ApiService.instance.createPppoeUser({
                          'router_id': _selectedRouterId,
                          'name': nameCtrl.text.trim(),
                          'password': passCtrl.text.trim(),
                          'profile': selectedProfile,
                          'service': 'pppoe',
                          'comment': commentCtrl.text.trim(),
                        });
                        _toast('User PPPoE berhasil dibuat di MikroTik');
                      }
                      _loadPppoe();
                    } catch (e) {
                      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
                    }
                  },
                  child: Text(isEdit ? 'Simpan Perubahan' : 'Buat User di MikroTik'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteSecret(String name) async {
    if (_selectedRouterId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus User PPPoE?'),
        content: Text('User "$name" akan dihapus permanen dari MikroTik dan koneksi aktifnya diputus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.instance.deletePppoeUser(_selectedRouterId!, name);
      _toast('User "$name" dihapus dari MikroTik');
      _loadPppoe();
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _syncUnsynced() async {
    if (_selectedRouterId == null) return;
    final unsynced = _secrets.where((s) => s['is_synced'] != true).toList();
    if (unsynced.isEmpty) {
      _toast('Semua user PPPoE sudah tersinkron ke database JARFI');
      return;
    }
    try {
      final count = await ApiService.instance.syncSecretsToJarfi(_selectedRouterId!, unsynced);
      _toast('Berhasil menyinkronkan $count user PPPoE ke database JARFI');
      _loadPppoe();
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _secrets.where((s) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return (s['name'] ?? '').toString().toLowerCase().contains(q) ||
          (s['profile'] ?? '').toString().toLowerCase().contains(q) ||
          (s['comment'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('PPPoE User MikroTik CRUD'),
        actions: [
          IconButton(onPressed: _syncUnsynced, icon: const Icon(Icons.sync_rounded), tooltip: 'Sync ke DB JARFI'),
          IconButton(onPressed: _loadPppoe, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showForm(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('PPPoE Baru'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Column(
              children: [
                if (_routers.isNotEmpty)
                  DropdownButtonFormField<int>(
                    value: _selectedRouterId,
                    decoration: const InputDecoration(
                      labelText: 'Pilih Router MikroTik',
                      prefixIcon: Icon(Icons.router_rounded),
                    ),
                    items: _routers
                        .map((r) => DropdownMenuItem<int>(
                              value: (r['id'] as num).toInt(),
                              child: Text('${r['name']} (${r['ip_address']})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      setState(() => _selectedRouterId = v);
                      _loadPppoe();
                    },
                  ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'Cari username, profile, atau komentar...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadPppoe,
                    child: filtered.isEmpty
                        ? const Center(child: Text('Belum ada PPPoE secret ditemukan.'))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final s = filtered[idx];
                              final online = s['is_online'] == true;
                              final disabled = s['disabled'] == true;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  leading: CircleAvatar(
                                    backgroundColor: (disabled
                                            ? Colors.grey
                                            : (online ? AppColors.success : AppColors.warning))
                                        .withValues(alpha: 0.18),
                                    child: Icon(
                                      disabled ? Icons.block_rounded : (online ? Icons.wifi_rounded : Icons.wifi_off_rounded),
                                      color: disabled ? Colors.grey : (online ? AppColors.success : AppColors.warning),
                                    ),
                                  ),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          s['name']?.toString() ?? '-',
                                          style: const TextStyle(fontWeight: FontWeight.w800),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (s['is_synced'] == true)
                                        const Icon(Icons.verified_rounded, size: 16, color: AppColors.primary),
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Profile: ${s['profile']} • Pass: ${s['password']}'),
                                      if (online)
                                        Text(
                                          'IP: ${s['active_ip']} • Uptime: ${s['active_uptime']}',
                                          style: const TextStyle(fontSize: 11, color: AppColors.success),
                                        ),
                                    ],
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (val) {
                                      if (val == 'edit') _showForm(existing: s);
                                      if (val == 'delete') _deleteSecret(s['name'].toString());
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'edit', child: Text('Edit Secret')),
                                      PopupMenuItem(value: 'delete', child: Text('Hapus dari MikroTik')),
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
