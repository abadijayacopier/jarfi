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
  final _neonCtrl = TextEditingController();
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
    _sheetsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final s = await ApiService.instance.getSettings();
      if (!mounted) return;
      setState(() {
        _neonCtrl.text = s['neon_db_url']?.toString() ?? '';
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
        'sheets_webhook_url': _sheetsCtrl.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konfigurasi Neon & Spreadsheet tersimpan!'), backgroundColor: AppColors.success),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppColors.danger),
      );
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
        sheetsWebhookUrl: _sheetsCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _lastResult = 'Berhasil sinkronisasi ($target)!\n${res['results']}';
        _syncing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lastResult = 'Gagal: ${e.toString().replaceFirst('Exception: ', '')}';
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
                            Text('Neon PostgreSQL Cloud', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Otomatis membuat tabel jarfi_customers, jarfi_invoices, jarfi_tickets dan menyinkronkan data dari server JARFI.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _neonCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Neon Connection String',
                            hintText: 'postgresql://user:pass@ep-xxx.neon.tech/neondb?sslmode=require',
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _syncing ? null : () => _runSync('neon'),
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                            icon: const Icon(Icons.cloud_upload_rounded),
                            label: const Text('Sync & Auto-Tabel ke Neon DB'),
                          ),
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
                          'Otomatis membuat tab sheet (Pelanggan, Tagihan, Gangguan, ODP) di Google Spreadsheet Anda.',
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
