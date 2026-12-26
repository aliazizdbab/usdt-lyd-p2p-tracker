import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.releaseUrl,
    this.apkDownloadUrl,
    this.apkFileName,
    this.hasUpdate = false,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String releaseUrl;
  final String? apkDownloadUrl;
  final String? apkFileName;
  final bool hasUpdate;
}

class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<UpdateInfo> checkForUpdates({required String githubRepo}) async {
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version;

    final uri = Uri.parse(
      'https://api.github.com/repos/$githubRepo/releases/latest',
    );
    final response = await _client.get(
      uri,
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'usdt-lyd-p2p-tracker-android',
      },
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode == 404) {
      return UpdateInfo(
        currentVersion: currentVersion,
        latestVersion: currentVersion,
        releaseNotes: '',
        releaseUrl: 'https://github.com/$githubRepo/releases',
        hasUpdate: false,
      );
    }

    if (response.statusCode != 200) {
      throw HttpException(
        'GitHub Releases returned HTTP ${response.statusCode}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final rawTag = (data['tag_name'] as String?) ?? currentVersion;
    final latestVersion = rawTag.replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final releaseNotes = (data['body'] as String?) ?? '';
    final releaseUrl = (data['html_url'] as String?) ??
        'https://github.com/$githubRepo/releases';

    String? apkUrl;
    String? apkName;
    final assets = (data['assets'] as List<dynamic>?) ?? const [];
    for (final asset in assets) {
      if (asset is! Map<String, dynamic>) continue;
      final name = (asset['name'] as String?) ?? '';
      final url = (asset['browser_download_url'] as String?) ?? '';
      if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
        apkUrl = url;
        apkName = name;
        break;
      }
    }

    final hasUpdate = _compareSemver(latestVersion, currentVersion) > 0;

    return UpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latestVersion,
      releaseNotes: releaseNotes,
      releaseUrl: releaseUrl,
      apkDownloadUrl: apkUrl,
      apkFileName: apkName,
      hasUpdate: hasUpdate,
    );
  }

  /// Opens the APK download URL in the system browser/downloader or falls back
  /// to the GitHub Releases page so Android can install the update seamlessly.
  Future<bool> launchUpdateDownload(UpdateInfo info) async {
    final target = info.apkDownloadUrl ?? info.releaseUrl;
    final uri = Uri.tryParse(target);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Optional helper to download the APK directly to app cache storage.
  Future<File> downloadApk(
    UpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    final url = info.apkDownloadUrl;
    if (url == null || url.isEmpty) {
      throw StateError('No APK asset found in this GitHub release.');
    }

    final request = http.Request('GET', Uri.parse(url));
    final streamed = await _client.send(request);
    if (streamed.statusCode != 200) {
      throw HttpException('APK download failed with HTTP ${streamed.statusCode}');
    }

    final total = streamed.contentLength ?? 0;
    final dir = await getTemporaryDirectory();
    final safeName = info.apkFileName ?? 'usdt_lyd_tracker_${info.latestVersion}.apk';
    final file = File(p.join(dir.path, safeName));
    final sink = file.openWrite();

    var received = 0;
    await for (final chunk in streamed.stream) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0 && onProgress != null) {
        onProgress(received / total);
      }
    }
    await sink.close();
    return file;
  }

  int _compareSemver(String a, String b) {
    final pa = a.split(RegExp(r'[.+-]')).map((e) => int.tryParse(e) ?? 0).toList();
    final pb = b.split(RegExp(r'[.+-]')).map((e) => int.tryParse(e) ?? 0).toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  void dispose() => _client.close();
}
