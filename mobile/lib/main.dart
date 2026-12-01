import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/api_service.dart';
import 'theme/app_theme.dart';
import 'screens/login_screen.dart';
import 'screens/home_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiService.instance.init();
  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('jarfi_dark_mode') ?? false;
  runApp(JarfiApp(initialDarkMode: isDark));
}

class JarfiApp extends StatefulWidget {
  final bool initialDarkMode;

  const JarfiApp({super.key, required this.initialDarkMode});

  @override
  State<JarfiApp> createState() => _JarfiAppState();
}

class _JarfiAppState extends State<JarfiApp> {
  late bool _isDarkMode;
  late bool _authenticated;

  @override
  void initState() {
    super.initState();
    _isDarkMode = widget.initialDarkMode;
    _authenticated = ApiService.instance.isLoggedIn;
  }

  Future<void> _toggleTheme() async {
    setState(() => _isDarkMode = !_isDarkMode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('jarfi_dark_mode', _isDarkMode);
  }

  Future<void> _handleLogout() async {
    await ApiService.instance.logout();
    if (mounted) setState(() => _authenticated = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JARFI NOC Mobile',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: _authenticated
          ? HomeShell(
              onToggleTheme: _toggleTheme,
              isDarkMode: _isDarkMode,
              onLogout: _handleLogout,
            )
          : LoginScreen(
              onLoginSuccess: () => setState(() => _authenticated = true),
            ),
    );
  }
}
