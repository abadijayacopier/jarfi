import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';

class UpdateDialog extends StatefulWidget {
  final UpdateInfo info;

  const UpdateDialog({super.key, required this.info});

  static Future<void> checkAndShow(BuildContext context, {bool showIfUpToDate = false}) async {
    final info = await UpdateService.checkForUpdate();
    if (!context.mounted) return;
    if (info == null) {
      if (showIfUpToDate) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengecek pembaruan. Periksa koneksi internet.')),
        );
      }
      return;
    }

    if (info.hasUpdate) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => UpdateDialog(info: info),
      );
    } else if (showIfUpToDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Aplikasi sudah versi terbaru (v${info.currentVersion})'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String _statusText = '';
  String? _errorText;

  Future<void> _startUpdate() async {
    final apkUrl = widget.info.apkDownloadUrl;
    if (apkUrl == null || apkUrl.isEmpty) {
      final uri = Uri.parse(widget.info.releaseHtmlUrl);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0;
      _errorText = null;
      _statusText = 'Menyiapkan unduhan APK...';
    });

    try {
      await UpdateService.downloadAndInstallApk(
        apkUrl: apkUrl,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            if (total > 0) {
              _progress = received / total;
              final mbRec = (received / 1048576).toStringAsFixed(1);
              final mbTot = (total / 1048576).toStringAsFixed(1);
              _statusText = 'Mengunduh $mbRec MB / $mbTot MB (${(_progress * 100).toStringAsFixed(0)}%)';
            } else {
              final mbRec = (received / 1048576).toStringAsFixed(1);
              _statusText = 'Mengunduh $mbRec MB...';
            }
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _statusText = 'Unduhan selesai! Membuka installer Android...';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _errorText = 'Gagal mengunduh: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: AppColors.cardDark,
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primary, AppColors.secondary],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.system_update_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pembaruan Tersedia!',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'v${widget.info.currentVersion}  →  v${widget.info.latestVersion}',
                        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              constraints: const BoxConstraints(maxHeight: 150),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceDark,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderDark),
              ),
              child: SingleChildScrollView(
                child: Text(
                  widget.info.releaseNotes,
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.45),
                ),
              ),
            ),
            if (_downloading) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  minHeight: 10,
                  backgroundColor: AppColors.surfaceDark,
                  valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _statusText,
                style: const TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600),
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Text(_errorText!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                if (!_downloading)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.borderDark),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Nanti Saja', style: TextStyle(color: Colors.white70)),
                    ),
                  ),
                if (!_downloading) const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _downloading ? null : _startUpdate,
                    icon: Icon(_downloading ? Icons.downloading_rounded : Icons.download_rounded, size: 18),
                    label: Text(_downloading ? 'Mengunduh...' : 'Update & Instal'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
