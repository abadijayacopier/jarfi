import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/update_dialog.dart';
import 'pppoe_screen.dart';
import 'finance_screen.dart';
import 'tickets_screen.dart';
import 'ftth_map_screen.dart';
import 'fiber_calculator_screen.dart';
import 'cloud_sync_screen.dart';
import 'settings_screen.dart';
import 'about_screen.dart';

class MoreMenuScreen extends StatelessWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;
  final VoidCallback onLogout;

  const MoreMenuScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
    required this.onLogout,
  });

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Semua Menu NOC')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              leading: const CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.primary,
                child: Icon(Icons.admin_panel_settings_rounded, color: Colors.white),
              ),
              title: Text(ApiService.instance.userName ?? 'Admin NOC',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${ApiService.instance.userEmail ?? "Offline Mode"}\n${ApiService.instance.baseUrl}',
                  style: const TextStyle(fontSize: 11.5)),
              isThreeLine: true,
              trailing: IconButton(
                onPressed: onToggleTheme,
                icon: Icon(isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _section('JARINGAN & TEKNISI'),
          _tile(context, 'PPPoE User MikroTik (CRUD)', 'Kelola secret PPPoE langsung ke RouterOS', Icons.vpn_key_rounded, AppColors.primary, const PppoeScreen()),
          _tile(context, 'Perbaikan Gangguan', 'Tiket laporan gangguan & progres teknisi', Icons.build_circle_rounded, AppColors.danger, const TicketsScreen()),
          _tile(context, 'Peta FTTH & Fiber Optic', 'Peta ODP, pelanggan & jalur kabel fiber', Icons.map_rounded, const Color(0xFF14B8A6), const FtthMapScreen()),
          _tile(context, 'Kalkulator Redaman Fiber Optic', 'Hitung rasio splitter FBT/PLC & Rx Power ONU', Icons.calculate_rounded, AppColors.warning, const FiberCalculatorScreen()),

          const SizedBox(height: 14),
          _section('KEUANGAN & CLOUD'),
          _tile(context, 'Manajemen Laporan Keuangan', 'Ringkasan pemasukan, piutang & grafik', Icons.bar_chart_rounded, AppColors.secondary, const FinanceScreen()),
          _tile(context, 'Database Neon & Spreadsheet', 'Sync cloud & auto-buat sheet Google Sheets', Icons.cloud_sync_rounded, AppColors.purple, const CloudSyncScreen()),

          const SizedBox(height: 14),
          _section('SISTEM & APLIKASI'),
          _tile(context, 'Pengaturan & Log Aktivitas', 'Nama WiFi, alamat, HP, info pembayaran & log', Icons.settings_rounded, Colors.blueGrey, const SettingsScreen()),
          _tile(context, 'Tentang Aplikasi', 'Developer Supriyanto Abadi Jaya • 085655620979', Icons.info_outline_rounded, AppColors.primary, const AboutScreen()),
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.success,
                child: Icon(Icons.system_update_rounded, color: Colors.white, size: 20),
              ),
              title: const Text('Cek Pembaruan (Auto Update)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: const Text('Unduh & instal APK versi terbaru', style: TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => UpdateDialog.checkAndShow(context, showIfUpToDate: true),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onLogout,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: const BorderSide(color: AppColors.danger),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Keluar / Ganti Server'),
          ),
        ],
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(title,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 1)),
    );
  }

  Widget _tile(BuildContext context, String title, String subtitle, IconData icon, Color color, Widget page) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.18),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => _open(context, page),
      ),
    );
  }
}
