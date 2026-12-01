import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';

class UpdateDialog extends StatefulWidget {
  final UpdateInfo info;

  const UpdateDialog({super.key, required this.info});

  static bool _alreadyCheckedThisLaunch = false;

  static Future<void> checkAndShow(BuildContext context, {bool showIfUpToDate = false}) async {
    if (!showIfUpToDate && _alreadyCheckedThisLaunch) return;
    _alreadyCheckedThisLaunch = true;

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
      await showModalBottomSheet(
        context: context,
        isDismissible: false,
        enableDrag: false,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => UpdateDialog(info: info),
      );
    } else if (showIfUpToDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Aplikasi sudah versi terbaru (v${info.currentVersion})'),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _downloading = false;
  bool _done = false;
  double _progress = 0;
  String _sizeText = '';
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
      _done = false;
      _progress = 0;
      _errorText = null;
      _sizeText = 'Menghubungkan ke server rilis...';
    });

    try {
      await UpdateService.downloadAndInstallApk(
        apkUrl: apkUrl,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            if (total > 0) {
              _progress = (received / total).clamp(0.0, 1.0);
              final mbRec = (received / 1048576).toStringAsFixed(1);
              final mbTot = (total / 1048576).toStringAsFixed(1);
              _sizeText = '$mbRec MB dari $mbTot MB';
            } else {
              final mbRec = (received / 1048576).toStringAsFixed(1);
              _sizeText = '$mbRec MB terunduh...';
            }
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _done = true;
        _progress = 1.0;
        _sizeText = 'Unduhan selesai! Membuka installer APK...';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _errorText = 'Gagal mengunduh APK: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pct = (_progress * 100).toStringAsFixed(0);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar ala Gojek Bottom Sheet
          Container(
            width: 42,
            height: 5,
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 18),

          // Hero Icon
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _done ? Icons.check_circle_rounded : Icons.rocket_launch_rounded,
              color: AppColors.primary,
              size: 38,
            ),
          ),
          const SizedBox(height: 14),

          Text(
            _downloading
                ? (_done ? 'Siap Diinstal!' : 'Mengunduh Pembaruan...')
                : 'Pembaruan Aplikasi Tersedia!',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'Versi ${widget.info.currentVersion}  →  v${widget.info.latestVersion}',
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (!_downloading)
            Container(
              constraints: const BoxConstraints(maxHeight: 135),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceDark : const Color(0xFFF5F7F9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Yang Baru:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    const SizedBox(height: 4),
                    Text(
                      widget.info.releaseNotes,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white70 : Colors.black87,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_downloading) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _sizeText,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '$pct%',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: _progress > 0 ? _progress : null,
                      minHeight: 11,
                      backgroundColor: Colors.grey.withValues(alpha: 0.2),
                      valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(_errorText!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],

          const SizedBox(height: 20),

          Row(
            children: [
              if (!_downloading) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Nanti Saja'),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _downloading ? null : _startUpdate,
                  icon: Icon(_downloading ? Icons.downloading_rounded : Icons.download_rounded, size: 18),
                  label: Text(_downloading ? 'Mengunduh ($pct%)...' : 'Update & Instal'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
