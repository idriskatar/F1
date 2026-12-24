import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/desktop_window.dart';
import 'core/theme/app_theme.dart';
import 'data/remote/jolpica_repository.dart';
import 'data/remote/news_repository.dart';
import 'data/remote/replay_repository.dart';
import 'features/shell/app_shell.dart';

/// Masaüstünde liste ve sayfaların fareyle sürüklenerek kaydırılmasını sağlar;
/// böylece mobildeki “aşağı çekip yenile” davranışı masaüstünde de çalışır.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

class F1TrackerApp extends StatefulWidget {
  const F1TrackerApp({super.key, this.repository, this.newsRepository, this.replayRepository, this.clock});

  /// Testlerde sahte veri kaynağı vermek için; boşsa uygulama kendi
  /// [JolpicaRepository] örneğini oluşturur ve kapatır.
  final JolpicaRepository? repository;
  final NewsRepository? newsRepository;
  final ReplayRepository? replayRepository;

  /// Testlerde sabit saat vermek için; boşsa `DateTime.now` kullanılır.
  final DateTime Function()? clock;

  @override
  State<F1TrackerApp> createState() => _F1TrackerAppState();
}

class _F1TrackerAppState extends State<F1TrackerApp> {
  String _themeId = 'dark';

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('f1_tracker_theme');
      if (mounted && saved != null && {'dark', 'light', 'pitwall'}.contains(saved)) {
        setState(() => _themeId = saved);
        unawaited(applyDesktopTitleBarTheme(saved));
      }
    } catch (_) {
      // Keep the default dark theme when platform preferences are unavailable.
    }
    // Kayıtlı tema yoksa varsayılan koyu tema için de başlığı ayarla.
    unawaited(applyDesktopTitleBarTheme(_themeId));
  }

  Future<void> _setTheme(String id) async {
    setState(() => _themeId = id);
    unawaited(applyDesktopTitleBarTheme(id));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('f1_tracker_theme', id);
    } catch (_) {
      // The selected theme remains active for this app session.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'F1 Tracker',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _AppScrollBehavior(),
      theme: AppTheme.forId(_themeId),
      home: AppShell(
        repository: widget.repository,
        newsRepository: widget.newsRepository,
        replayRepository: widget.replayRepository,
        clock: widget.clock,
        themeId: _themeId,
        onThemeChanged: _setTheme,
        autoCheckUpdate: widget.repository == null,
      ),
    );
  }
}
