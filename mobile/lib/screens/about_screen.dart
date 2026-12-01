import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../widgets/update_dialog.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String _version = '1.0.0';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = '${info.version} (Build ${info.buildNumber})');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tentang Aplikasi')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [AppColors.primary, AppColors.secondary]),
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8)),
                ],
              ),
              child: const Icon(Icons.router_rounded, size: 46, color: Colors.white),
            ),
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text('JARFI NOC MOBILE', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text('Versi $_version', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 22),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('INFORMASI DEVELOPER',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary, letterSpacing: 1)),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: AppColors.secondary,
                        child: Icon(Icons.person_rounded, color: Colors.white, size: 28),
                      ),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Supriyanto Abadi Jaya',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            SizedBox(height: 2),
                            Text('085655620979',
                                style: TextStyle(fontSize: 14, color: AppColors.primary, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse('https://wa.me/6285655620979?text=${Uri.encodeComponent("Halo Pak Supriyanto Abadi Jaya, saya pengguna aplikasi JARFI NOC Mobile.")}'),
                            mode: LaunchMode.externalApplication,
                          ),
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                          icon: const Icon(Icons.chat_rounded, size: 18),
                          label: const Text('WhatsApp'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => launchUrl(Uri.parse('tel:085655620979')),
                          icon: const Icon(Icons.phone_rounded, size: 18),
                          label: const Text('Telepon'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          Card(
            child: ListTile(
              leading: const Icon(Icons.system_update_rounded, color: AppColors.primary),
              title: const Text('Cek Pembaruan Aplikasi', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Periksa versi APK terbaru dari GitHub Releases'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => UpdateDialog.checkAndShow(context, showIfUpToDate: true),
            ),
          ),

          const SizedBox(height: 20),
          const Text(
            '© 2026 Supriyanto Abadi Jaya — JARFI ISP Management System.\nDirancang untuk operasional NOC, MikroTik, FTTH & Kasir WiFi modern.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: Colors.grey, height: 1.5),
          ),
        ],
      ),
    );
  }
}
