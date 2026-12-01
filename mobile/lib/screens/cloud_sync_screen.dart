import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class CloudSyncScreen extends StatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  State<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends State<CloudSyncScreen> {
  static const String _defaultNeonRestUrl =
      'https://ep-bold-base-a19sjdn2.apirest.ap-southeast-1.aws.neon.tech/neondb/rest/v1';

  final _neonCtrl = TextEditingController(text: _defaultNeonRestUrl);
  final _neonTokenCtrl = TextEditingController();
  final _sheetsCtrl = TextEditingController();
  bool _loading = true;
  bool _syncing = false;
  String? _lastResult;

  static const String _appsScriptCode = '''function doPost(e) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var payload = JSON.parse(e.postData.contents);
  var sheetsData = payload.sheets || {};

  Object.keys(sheetsData).forEach(function(sheetName) {
    var rows = sheetsData[sheetName] || [];
    var sheet = ss.getSheetByName(sheetName);
    if (!sheet) {
      sheet = ss.insertSheet(sheetName); // Auto membuat sheet baru!
    }
    sheet.clear();
    if (rows.length > 0) {
      var headers = Object.keys(rows[0]);
      sheet.appendRow(headers);
      rows.forEach(function(row) {
        sheet.appendRow(headers.map(function(h) { return row[h] == null ? '' : row[h]; }));
      });
    }
  });

  return ContentService
    .createTextOutput(JSON.stringify({ success: true, message: 'Auto-sheet synced' }))
    .setMimeType(ContentService.MimeType.JSON);
}''';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _neonCtrl.dispose();
    _neonTokenCtrl.dispose();
    _sheetsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final s = await ApiService.instance.getSettings();
      if (!mounted) return;
      final savedNeon = s['neon_db_url']?.toString() ?? '';
      setState(() {
        _neonCtrl.text = savedNeon.isNotEmpty ? savedNeon : _defaultNeonRestUrl;
        _neonTokenCtrl.text = s['neon_api_token']?.toString() ?? '';
        _sheetsCtrl.text = s['sheets_webhook_url']?.toString() ?? '';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveUrls() async {
    try {
      await ApiService.instance.saveSettings({
        'neon_db_url': _neonCtrl.text.trim(),
        'neon_api_token': _neonTokenCtrl.text.trim(),
        'sheets_webhook_url': _sheetsCtrl.text.trim(),
      });
    } catch (_) {
      // Allow direct test even if local server is offline
    }
  }

  Future<void> _testNeonDirect() async {
    setState(() {
      _syncing = true;
      _lastResult = null;
    });
    try {
      final res = await ApiService.instance.testNeonRestDirect(
        _neonCtrl.text.trim(),
        token: _neonTokenCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _lastResult = '✅ Koneksi langsung ke Neon Data API BERHASIL (HTTP ${res['status']})!';
        _syncing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lastResult = '⚠️ Tes Neon: ${e.toString().replaceFirst('Exception: ', '')}';
        _syncing = false;
      });
    }
  }

  Future<void> _runSync(String target) async {
    setState(() {
      _syncing = true;
      _lastResult = null;
    });
    try {
      await _saveUrls();
      final res = await ApiService.instance.syncCloud(
        target: target,
        neonUrl: _neonCtrl.text.trim(),
        neonApiToken: _neonTokenCtrl.text.trim(),
        sheetsWebhookUrl: _sheetsCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _lastResult = '✅ Berhasil sinkronisasi ($target)!\n${res['results']}';
        _syncing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lastResult = '❌ Gagal: ${e.toString().replaceFirst('Exception: ', '')}';
        _syncing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Integrasi Neon & Spreadsheet')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Neon PostgreSQL Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.storage_rounded, color: AppColors.success),
                            SizedBox(width: 8),
                            Text('Neon Data API / PostgreSQL', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Mendukung Neon Data API (REST v1) dan PostgreSQL Connection String untuk sinkronisasi 9 tabel JARFI.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _neonCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Neon Data API (REST v1) / Postgres URL',
                            hintText: _defaultNeonRestUrl,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _neonTokenCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Bearer / JWT Token (Opsional jika Data API diproteksi)',
                            hintText: 'Kosongkan jika akses public/anon diaktifkan',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _syncing ? null : _testNeonDirect,
                                icon: const Icon(Icons.wifi_tethering_rounded, size: 17),
                                label: const Text('Tes Neon'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton.icon(
                                onPressed: _syncing ? null : () => _runSync('neon'),
                                style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                                icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                                label: const Text('Sync 9 Tabel ke Neon'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // Google Sheets Auto-Create Sheet Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.table_chart_rounded, color: AppColors.primary),
                            SizedBox(width: 8),
                            Text('Google Spreadsheet (Auto-Buat Sheet)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Otomatis membuat tab sheet (Pelanggan, Tagihan, Gangguan, ODP, Router, Paket) di Google Spreadsheet Anda.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _sheetsCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Google Apps Script Web App URL',
                            hintText: 'https://script.google.com/macros/s/.../exec',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Clipboard.setData(const ClipboardData(text: _appsScriptCode));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Kode Code.gs disalin! Tempel di Extensions > Apps Script.')),
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('Salin Code.gs'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _syncing ? null : () => _runSync('sheets'),
                                icon: const Icon(Icons.sync_rounded, size: 18),
                                label: const Text('Sync Sheets'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                ElevatedButton.icon(
                  onPressed: _syncing ? null : () => _runSync('all'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  icon: _syncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.cloud_done_rounded),
                  label: Text(_syncing ? 'Sedang Menyinkronkan...' : 'Sync Semua (Neon + Spreadsheet)'),
                ),

                if (_lastResult != null) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(_lastResult!, style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
