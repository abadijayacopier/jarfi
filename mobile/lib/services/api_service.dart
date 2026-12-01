import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  static const _prefBaseUrl = 'jarfi_base_url';
  static const _prefCookie = 'jarfi_session_cookie';
  static const _prefUserName = 'jarfi_user_name';
  static const _prefUserEmail = 'jarfi_user_email';
  static const _prefUserRole = 'jarfi_user_role';

  String _baseUrl = 'http://192.168.1.100:3000';
  String? _sessionCookie;
  String? userName;
  String? userEmail;
  String? userRole;

  late Dio _dio;

  String get baseUrl => _baseUrl;
  bool get isLoggedIn => userEmail != null && userEmail!.isNotEmpty;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = prefs.getString(_prefBaseUrl) ?? 'http://192.168.1.100:3000';
    _sessionCookie = prefs.getString(_prefCookie);
    userName = prefs.getString(_prefUserName);
    userEmail = prefs.getString(_prefUserEmail);
    userRole = prefs.getString(_prefUserRole);
    _rebuildDio();
  }

  void _rebuildDio() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 20),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (_sessionCookie != null && _sessionCookie!.isNotEmpty) {
            options.headers['Cookie'] = _sessionCookie;
          }
          handler.next(options);
        },
        onResponse: (response, handler) async {
          final setCookies = response.headers['set-cookie'];
          if (setCookies != null && setCookies.isNotEmpty) {
            final sessionPart = setCookies
                .map((c) => c.split(';').first)
                .join('; ');
            _sessionCookie = sessionPart;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefCookie, sessionPart);
          }
          handler.next(response);
        },
      ),
    );
  }

  Future<void> setBaseUrl(String url) async {
    var clean = url.trim();
    if (clean.endsWith('/')) clean = clean.substring(0, clean.length - 1);
    if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
      clean = 'http://$clean';
    }
    _baseUrl = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefBaseUrl, clean);
    _rebuildDio();
  }

  String _extractError(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['error'] != null) {
        return data['error'].toString();
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.connectionError) {
        return 'Tidak dapat terhubung ke server ($_baseUrl). Pastikan IP/URL benar & server aktif.';
      }
      return e.message ?? 'Kesalahan jaringan';
    }
    return e.toString();
  }

  // ==================== AUTH ====================
  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final res = await _dio.post('/api/auth/login', data: {
        'email': email.trim(),
        'password': password,
      });
      final data = Map<String, dynamic>.from(res.data);
      final user = data['user'] as Map<String, dynamic>?;
      if (user != null) {
        userName = user['name']?.toString() ?? 'Admin';
        userEmail = user['email']?.toString() ?? email;
        userRole = user['role']?.toString() ?? 'ADMIN';
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefUserName, userName!);
        await prefs.setString(_prefUserEmail, userEmail!);
        await prefs.setString(_prefUserRole, userRole!);
      }
      return data;
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post('/api/auth/logout');
    } catch (_) {}
    _sessionCookie = null;
    userName = null;
    userEmail = null;
    userRole = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefCookie);
    await prefs.remove(_prefUserName);
    await prefs.remove(_prefUserEmail);
    await prefs.remove(_prefUserRole);
  }

  // ==================== DASHBOARD & MONITORING ====================
  Future<Map<String, dynamic>> getDashboardStats() async {
    try {
      final res = await _dio.get('/api/dashboard/stats');
      return Map<String, dynamic>.from(res.data);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<List<Map<String, dynamic>>> getRouters() async {
    try {
      final res = await _dio.get('/api/routers');
      return List<Map<String, dynamic>>.from(res.data['routers'] ?? []);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<List<Map<String, dynamic>>> getMikrotikLogs(int routerId) async {
    try {
      final res = await _dio.get('/api/mikrotik/logs', queryParameters: {'router_id': routerId});
      return List<Map<String, dynamic>>.from(res.data['logs'] ?? []);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== CUSTOMERS ====================
  Future<List<Map<String, dynamic>>> getCustomers() async {
    try {
      final res = await _dio.get('/api/customers');
      return List<Map<String, dynamic>>.from(res.data['customers'] ?? []);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<List<Map<String, dynamic>>> getPackages() async {
    try {
      final res = await _dio.get('/api/packages');
      return List<Map<String, dynamic>>.from(res.data['packages'] ?? []);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> createCustomer(Map<String, dynamic> payload) async {
    try {
      await _dio.post('/api/customers', data: payload);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> updateCustomer(Map<String, dynamic> payload) async {
    try {
      await _dio.put('/api/customers', data: payload);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> deleteCustomer(int id) async {
    try {
      await _dio.delete('/api/customers', queryParameters: {'id': id});
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> toggleIsolateCustomer({required int customerId, required String action}) async {
    try {
      await _dio.post('/api/mikrotik/isolate', data: {
        'customer_id': customerId,
        'action': action, // 'isolate' or 'unisolate'
      });
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== PPPOE MIKROTIK CRUD ====================
  Future<Map<String, dynamic>> getPppoeUsers(int routerId) async {
    try {
      final res = await _dio.get('/api/mikrotik/pppoe', queryParameters: {'router_id': routerId});
      return Map<String, dynamic>.from(res.data);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> createPppoeUser(Map<String, dynamic> payload) async {
    try {
      await _dio.post('/api/mikrotik/pppoe', data: payload);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> updatePppoeUser(Map<String, dynamic> payload) async {
    try {
      await _dio.put('/api/mikrotik/pppoe', data: payload);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> deletePppoeUser(int routerId, String name) async {
    try {
      await _dio.delete('/api/mikrotik/pppoe', queryParameters: {
        'router_id': routerId,
        'name': name,
      });
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<int> syncSecretsToJarfi(int routerId, List<Map<String, dynamic>> secrets) async {
    try {
      final res = await _dio.post('/api/mikrotik/secrets', data: {
        'router_id': routerId,
        'secrets': secrets,
      });
      return (res.data['count'] as num?)?.toInt() ?? 0;
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== KASIR & INVOICES ====================
  Future<List<Map<String, dynamic>>> getInvoices() async {
    try {
      final res = await _dio.get('/api/invoices');
      return List<Map<String, dynamic>>.from(res.data['invoices'] ?? []);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<Map<String, dynamic>> payInvoice({
    int? invoiceId,
    int? customerId,
    num? amount,
    String? billingMonth,
    required String paymentMethod,
  }) async {
    try {
      final res = await _dio.post('/api/invoices/pay', data: {
        if (invoiceId != null) 'invoice_id': invoiceId,
        if (customerId != null) 'customer_id': customerId,
        if (amount != null) 'amount': amount,
        if (billingMonth != null) 'billing_month': billingMonth,
        'payment_method': paymentMethod,
        'cashier_name': userName ?? 'Admin Kasir',
      });
      return Map<String, dynamic>.from(res.data);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== FINANCE & REPORTS ====================
  Future<Map<String, dynamic>> getFinanceReport({String? start, String? end}) async {
    try {
      final res = await _dio.get('/api/reports', queryParameters: {
        'type': 'finance',
        if (start != null) 'start': start,
        if (end != null) 'end': end,
      });
      return Map<String, dynamic>.from(res.data);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<List<Map<String, dynamic>>> getJournalEntries() async {
    try {
      final res = await _dio.get('/api/journal');
      return List<Map<String, dynamic>>.from(res.data['entries'] ?? res.data['journals'] ?? []);
    } catch (_) {
      return [];
    }
  }

  Future<void> addJournalEntry(Map<String, dynamic> payload) async {
    try {
      await _dio.post('/api/journal', data: payload);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== TICKETS (PERBAIKAN GANGGUAN) ====================
  Future<List<Map<String, dynamic>>> getTickets() async {
    try {
      final res = await _dio.get('/api/tickets');
      return List<Map<String, dynamic>>.from(res.data['tickets'] ?? []);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> createTicket(Map<String, dynamic> payload) async {
    try {
      await _dio.post('/api/tickets', data: payload);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> updateTicket(Map<String, dynamic> payload) async {
    try {
      await _dio.put('/api/tickets', data: payload);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> deleteTicket(int id) async {
    try {
      await _dio.delete('/api/tickets', queryParameters: {'id': id});
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== FTTH MAP & ODPs ====================
  Future<List<Map<String, dynamic>>> getOdps() async {
    try {
      final res = await _dio.get('/api/odps');
      return List<Map<String, dynamic>>.from(res.data['odps'] ?? []);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> createOdp({
    required String name,
    required double latitude,
    required double longitude,
    required int capacity,
  }) async {
    try {
      await _dio.post('/api/odps', data: {
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'capacity': capacity,
      });
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== SETTINGS & ACTIVITY LOGS ====================
  Future<Map<String, dynamic>> getSettings() async {
    try {
      final res = await _dio.get('/api/settings');
      return Map<String, dynamic>.from(res.data['settings'] ?? {});
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> saveSettings(Map<String, dynamic> settings) async {
    try {
      await _dio.post('/api/settings', data: settings);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<List<Map<String, dynamic>>> getActivityLogs() async {
    try {
      final res = await _dio.get('/api/activity-logs');
      return List<Map<String, dynamic>>.from(res.data['logs'] ?? []);
    } catch (_) {
      return [];
    }
  }

  // ==================== CLOUD SYNC (NEON & GOOGLE SHEETS) ====================
  Future<Map<String, dynamic>> syncCloud({
    required String target, // 'neon' | 'sheets' | 'all' | 'neon_test'
    String? neonUrl,
    String? neonApiToken,
    String? sheetsWebhookUrl,
  }) async {
    try {
      final res = await _dio.post('/api/integrations/sync', data: {
        'target': target,
        if (neonUrl != null && neonUrl.isNotEmpty) 'neon_url': neonUrl,
        if (neonApiToken != null && neonApiToken.isNotEmpty) 'neon_api_token': neonApiToken,
        if (sheetsWebhookUrl != null && sheetsWebhookUrl.isNotEmpty)
          'sheets_webhook_url': sheetsWebhookUrl,
      });
      return Map<String, dynamic>.from(res.data);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<Map<String, dynamic>> testNeonRestDirect(String restUrl, {String? token}) async {
    try {
      final clean = restUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10)));
      final headers = <String, dynamic>{'Accept': 'application/json'};
      if (token != null && token.trim().isNotEmpty) {
        headers['Authorization'] = 'Bearer ${token.trim()}';
      }
      final res = await dio.get('$clean/jarfi_customers?limit=1', options: Options(headers: headers));
      return {'success': true, 'status': res.statusCode, 'sample': res.data};
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  // ==================== DATABASE AUTO-SYNC ====================
  Future<Map<String, dynamic>> syncDatabase() async {
    try {
      final res = await _dio.post('/api/system/sync-db');
      return Map<String, dynamic>.from(res.data);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }
}
