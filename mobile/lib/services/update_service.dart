import 'dart:io';
import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class UpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String? apkDownloadUrl;
  final String releaseHtmlUrl;
  final bool hasUpdate;

  UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.releaseHtmlUrl,
    required this.hasUpdate,
  });
}

class UpdateService {
  static const String githubOwner = 'abadijayacopier';
  static const String githubRepo = 'jarfi';

  static Future<UpdateInfo?> checkForUpdate() async {
    try {
      final pkgInfo = await PackageInfo.fromPlatform();
      final currentVer = pkgInfo.version;

      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Accept': 'application/vnd.github+json'},
      ));

      final res = await dio.get(
        'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest',
      );
      if (res.statusCode != 200 || res.data == null) return null;

      final data = Map<String, dynamic>.from(res.data);
      final rawTag = (data['tag_name'] ?? '').toString();
      final latestVer = _normalizeVersion(rawTag);
      final notes = (data['body'] ?? 'Pembaruan performa dan fitur terbaru JARFI NOC Mobile.').toString();
      final htmlUrl = (data['html_url'] ?? 'https://github.com/$githubOwner/$githubRepo/releases').toString();

      String? apkUrl;
      final assets = (data['assets'] as List?) ?? [];
      for (final asset in assets) {
        final name = (asset['name'] ?? '').toString().toLowerCase();
        if (name.endsWith('.apk')) {
          apkUrl = asset['browser_download_url']?.toString();
          break;
        }
      }

      final hasUpdate = _isNewerVersion(currentVer, latestVer);

      return UpdateInfo(
        currentVersion: currentVer,
        latestVersion: latestVer.isEmpty ? rawTag : latestVer,
        releaseNotes: notes,
        apkDownloadUrl: apkUrl,
        releaseHtmlUrl: htmlUrl,
        hasUpdate: hasUpdate,
      );
    } catch (_) {
      return null;
    }
  }

  static String _normalizeVersion(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'^[^0-9]*'), '');
    final match = RegExp(r'(\d+\.\d+(\.\d+)?)').firstMatch(cleaned);
    return match?.group(1) ?? cleaned;
  }

  static bool _isNewerVersion(String current, String latest) {
    if (latest.isEmpty) return false;
    final cParts = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final lParts = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    while (cParts.length < 3) {
      cParts.add(0);
    }
    while (lParts.length < 3) {
      lParts.add(0);
    }
    for (int i = 0; i < 3; i++) {
      if (lParts[i] > cParts[i]) return true;
      if (lParts[i] < cParts[i]) return false;
    }
    return false;
  }

  static Future<File> downloadAndInstallApk({
    required String apkUrl,
    required void Function(int received, int total) onProgress,
  }) async {
    final dir = await getExternalStorageDirectory() ?? await getTemporaryDirectory();
    final filePath = '${dir.path}/jarfi_noc_update.apk';
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }

    final dio = Dio();
    await dio.download(
      apkUrl,
      filePath,
      onReceiveProgress: onProgress,
    );

    await OpenFilex.open(
      filePath,
      type: 'application/vnd.android.package-archive',
    );
    return file;
  }
}
