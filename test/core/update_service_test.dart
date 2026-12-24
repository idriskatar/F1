import 'dart:convert';

import 'package:f1_tracker/core/services/update_service.dart';
import 'package:f1_tracker/core/theme/app_theme.dart';
import 'package:f1_tracker/shared/widgets/update_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const sampleAssets = [
    UpdateAsset(name: 'F1-Tracker-Windows-v2.0.0.zip', downloadUrl: 'https://example.com/win.zip', sizeBytes: 15000000),
    UpdateAsset(name: 'F1-Tracker-Setup-v2.0.0.exe', downloadUrl: 'https://example.com/setup.exe', sizeBytes: 18500000),
    UpdateAsset(name: 'F1-Tracker-Android-v2.0.0.apk', downloadUrl: 'https://example.com/app.apk', sizeBytes: 22000000),
    UpdateAsset(name: 'F1-Tracker-Linux-v2.0.0.tar.gz', downloadUrl: 'https://example.com/linux.tar.gz', sizeBytes: 14000000),
    UpdateAsset(name: 'f1-tracker_2.0.0_amd64.deb', downloadUrl: 'https://example.com/app.deb', sizeBytes: 16000000),
    UpdateAsset(name: 'F1-Tracker-macOS-v2.0.0.zip', downloadUrl: 'https://example.com/mac.zip', sizeBytes: 19000000),
    UpdateAsset(name: 'F1-Tracker-v2.0.0.dmg', downloadUrl: 'https://example.com/app.dmg', sizeBytes: 20000000),
  ];

  test('selectPlatformAsset her platform için kurulum paketini arşive tercih eder', () {
    expect(selectPlatformAsset(sampleAssets, platform: 'windows')?.name, 'F1-Tracker-Setup-v2.0.0.exe');
    expect(selectPlatformAsset(sampleAssets, platform: 'android')?.name, 'F1-Tracker-Android-v2.0.0.apk');
    expect(selectPlatformAsset(sampleAssets, platform: 'linux')?.name, 'f1-tracker_2.0.0_amd64.deb');
    expect(selectPlatformAsset(sampleAssets, platform: 'macos')?.name, 'F1-Tracker-v2.0.0.dmg');
    expect(selectPlatformAsset(sampleAssets, platform: 'ios'), isNull);
  });

  test('selectPlatformAsset kurulum dosyası yoksa taşınabilir arşive düşer', () {
    const zipOnly = [
      UpdateAsset(name: 'F1-Tracker-Windows-v2.0.0.zip', downloadUrl: 'https://example.com/win.zip'),
      UpdateAsset(name: 'F1-Tracker-Linux-v2.0.0.tar.gz', downloadUrl: 'https://example.com/linux.tar.gz'),
    ];
    expect(selectPlatformAsset(zipOnly, platform: 'windows')?.name, 'F1-Tracker-Windows-v2.0.0.zip');
    expect(selectPlatformAsset(zipOnly, platform: 'linux')?.name, 'F1-Tracker-Linux-v2.0.0.tar.gz');
  });

  test('formatAssetSize bayt değerini okunabilir metne çevirir', () {
    expect(formatAssetSize(0), '');
    expect(formatAssetSize(512), '512 B');
    expect(formatAssetSize(2048), '2 KB');
    expect(formatAssetSize(18 * 1024 * 1024 + 512 * 1024), '18,5 MB');
  });

  test('checkForUpdate daha yeni sürümü ve platform paketini ayrıştırır', () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'tag_name': 'v2.0.0',
            'html_url': 'https://github.com/idriskatar/F1/releases/tag/v2.0.0',
            'body': '- Pozisyon değişim grafiği eklendi',
            'assets': [
              {
                'name': 'F1-Tracker-Setup-v2.0.0.exe',
                'browser_download_url': 'https://github.com/idriskatar/F1/releases/download/v2.0.0/F1-Tracker-Setup-v2.0.0.exe',
                'size': 18874368,
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        ));

    final info = await checkForUpdate(client: client, currentVersion: '1.8.3', platform: 'windows');
    expect(info, isNotNull);
    expect(info!.version, '2.0.0');
    expect(info.notes, '- Pozisyon değişim grafiği eklendi');
    expect(info.recommendedAsset?.name, 'F1-Tracker-Setup-v2.0.0.exe');
    expect(info.recommendedAsset?.sizeBytes, 18874368);
  });

  test('checkForUpdate aynı veya eski sürümde null döner', () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({'tag_name': 'v1.8.3', 'html_url': 'https://example.com', 'body': ''}),
          200,
        ));

    expect(await checkForUpdate(client: client, currentVersion: '1.8.3', platform: 'windows'), isNull);
  });

  testWidgets('UpdateBanner ve showUpdateDialog sürüm notlarını ve doğrudan indirme paketini gösterir', (tester) async {
    const info = UpdateInfo(
      version: '2.0.0',
      url: 'https://github.com/idriskatar/F1/releases/tag/v2.0.0',
      notes: 'Yeni Lap Chart özelliği eklendi.',
      recommendedAsset: UpdateAsset(
        name: 'F1-Tracker-Setup-v2.0.0.exe',
        downloadUrl: 'https://example.com/setup.exe',
        sizeBytes: 18874368,
      ),
    );
    var dismissed = false;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: Builder(
          builder: (context) => UpdateBanner(
            info: info,
            onInspect: () => showUpdateDialog(context, info),
            onDismiss: () => dismissed = true,
          ),
        ),
      ),
    ));

    expect(find.text('Yeni sürüm hazır: v2.0.0'), findsOneWidget);

    await tester.tap(find.byKey(const Key('update-banner-inspect')));
    await tester.pumpAndSettle();

    expect(find.text('Yeni sürüm: v2.0.0'), findsOneWidget);
    expect(find.text('F1-Tracker-Setup-v2.0.0.exe'), findsOneWidget);
    expect(find.textContaining('18,0 MB'), findsOneWidget);
    expect(find.text('Yeni Lap Chart özelliği eklendi.'), findsOneWidget);
    expect(find.text('Doğrudan indir'), findsOneWidget);
    expect(find.text('Release sayfası'), findsOneWidget);

    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('update-banner-dismiss')));
    expect(dismissed, isTrue);
  });
}
