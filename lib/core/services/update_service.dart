import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../app_info.dart';

/// GitHub Release içindeki indirilebilir tek bir paket (setup.exe, .apk, .deb, .dmg vb.).
class UpdateAsset {
  const UpdateAsset({required this.name, required this.downloadUrl, this.sizeBytes = 0});

  final String name;
  final String downloadUrl;
  final int sizeBytes;
}

/// GitHub'daki en son Release'i temsil eder.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.url,
    required this.notes,
    this.assets = const [],
    this.recommendedAsset,
  });

  final String version;
  final String url;
  final String notes;
  final List<UpdateAsset> assets;

  /// Çalışan platforma en uygun kurulum paketi; bulunamazsa null (release sayfasına düşülür).
  final UpdateAsset? recommendedAsset;
}

/// Bayt cinsinden dosya boyutunu okunabilir biçime çevirir ("18,4 MB", "820 KB").
String formatAssetSize(int bytes) {
  if (bytes <= 0) return '';
  const mb = 1024 * 1024;
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }
  const kb = 1024;
  if (bytes >= kb) {
    return '${(bytes / kb).round()} KB';
  }
  return '$bytes B';
}

/// Mevcut işletim sistemi için en uygun release paketini seçer.
/// Kurulum dosyaları (`.exe`, `.apk`, `.deb`, `.dmg`) taşınabilir arşivlere tercih edilir.
UpdateAsset? selectPlatformAsset(List<UpdateAsset> assets, {String? platform}) {
  if (assets.isEmpty) return null;
  final os = (platform ?? (kIsWeb ? '' : Platform.operatingSystem)).toLowerCase();

  UpdateAsset? findFirst(bool Function(String lowerName) test) {
    for (final asset in assets) {
      if (test(asset.name.toLowerCase())) return asset;
    }
    return null;
  }

  switch (os) {
    case 'windows':
      return findFirst((n) => n.endsWith('.exe')) ??
          findFirst((n) => n.contains('windows') && n.endsWith('.zip'));
    case 'android':
      return findFirst((n) => n.endsWith('.apk'));
    case 'linux':
      return findFirst((n) => n.endsWith('.deb')) ??
          findFirst((n) => n.contains('linux') && n.endsWith('.tar.gz'));
    case 'macos':
      return findFirst((n) => n.endsWith('.dmg')) ??
          findFirst((n) => n.contains('macos') && n.endsWith('.zip'));
    default:
      return null;
  }
}

/// GitHub Releases API'sinden daha yeni bir sürüm varsa bilgisini döndürür.
/// Ağ hatası veya API değişikliğinde `null` döner; uygulama normal çalışmaya devam eder.
Future<UpdateInfo?> checkForUpdate({
  http.Client? client,
  String? currentVersion,
  String? platform,
}) async {
  final ownClient = client == null;
  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient.get(
      Uri.parse(latestReleaseApiUrl),
      headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'f1-tracker'},
    );
    if (response.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final tag = (data['tag_name'] as String?)?.replaceFirst(RegExp(r'^v'), '').trim() ?? '';
    if (tag.isEmpty || !_isNewer(tag, currentVersion ?? appVersion)) return null;

    final rawAssets = data['assets'];
    final assets = <UpdateAsset>[
      if (rawAssets is List)
        for (final item in rawAssets)
          if (item is Map<String, dynamic> &&
              item['name'] is String &&
              item['browser_download_url'] is String)
            UpdateAsset(
              name: item['name'] as String,
              downloadUrl: item['browser_download_url'] as String,
              sizeBytes: item['size'] is num ? (item['size'] as num).round() : 0,
            ),
    ];

    return UpdateInfo(
      version: tag,
      url: (data['html_url'] as String?) ?? releasesPageUrl,
      notes: ((data['body'] as String?) ?? '').trim(),
      assets: assets,
      recommendedAsset: selectPlatformAsset(assets, platform: platform),
    );
  } catch (_) {
    return null;
  } finally {
    if (ownClient) httpClient.close();
  }
}

/// `1.10.0` > `1.9.0` gibi sayısal sürüm karşılaştırması yapar.
bool _isNewer(String candidate, String current) {
  List<int> parts(String value) => value
      .split(RegExp(r'[.+-]'))
      .map((e) => int.tryParse(e) ?? 0)
      .toList();
  final a = parts(candidate);
  final b = parts(current);
  for (var i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (av > bv) return true;
    if (av < bv) return false;
  }
  return false;
}
