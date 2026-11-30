import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

/// Masaüstü penceresinin boyut/konum/maximize durumunu saklar ve tema değişiminde
/// native başlık çubuğunu günceller. Mobil/web'de tüm çağrılar no-op'tur.

const _keyBounds = 'f1_tracker_window_bounds';
const _keyMaximized = 'f1_tracker_window_maximized';

Timer? _saveTimer;
Window? _trackedWindow;

bool get _isDesktop =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// Başlık rengi eşlemesi saf fonksiyon; test edilebilir.
Color titleBarBackground(String themeId) => switch (themeId) {
      'light' => const Color(0xFFFFFFFF),
      'pitwall' => const Color(0xFF07131B),
      _ => const Color(0xFF090A0D),
    };

Color titleBarForeground(String themeId) =>
    themeId == 'light' ? const Color(0xFF111111) : Colors.white;

/// Tema yüklenip değiştirildiğinde native başlığı yeniden renklendirir.
Future<void> applyDesktopTitleBarTheme(String themeId) async {
  if (!_isDesktop) return;
  final window = WindowManager.instance.getCurrent();
  if (window == null) return;
  try {
    window.setTitleBarColors(
      titleBarBackground(themeId).toNative(),
      titleBarForeground(themeId).toNative(),
    );
  } catch (_) {
    // Platform başlık rengini desteklemiyorsa mevcut görünüm korunur.
  }
}

Future<Window?> _currentWindow() async {
  for (var attempt = 0; attempt < 40; attempt++) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) return window;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return null;
}

/// Pencereyi varsayılan veya kaydedilmiş geometriyle hazırlar; değişiklikleri kaydeder.
Future<void> configureDesktopWindow() async {
  if (!_isDesktop) return;
  final window = await _currentWindow();
  if (window == null) return;
  try {
    window
      ..title = 'F1 Tracker'
      ..backgroundColor = const Color(0xFF090A0D).toNative()
      ..minimumSize = const Size(1000, 650).toNative();

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_keyBounds);
    var restored = false;
    if (saved != null && saved.length == 4) {
      final x = double.tryParse(saved[0]);
      final y = double.tryParse(saved[1]);
      final w = double.tryParse(saved[2]);
      final h = double.tryParse(saved[3]);
      if (x != null && y != null && w != null && h != null && w >= 1000 && h >= 650) {
        var position = Offset(x, y);
        try {
          final area = DisplayManager.instance.getPrimary().workArea.toRect();
          position = Offset(
            x.clamp(area.left, math.max(area.left, area.right - w)).toDouble(),
            y.clamp(area.top, math.max(area.top, area.bottom - h)).toDouble(),
          );
        } catch (_) {
          // Ekran bilgisi alınamazsa kaydedilen konum kullanılır.
        }
        window.position = position.toNative();
        window.setSize(Size(w, h).toNative(), false);
        restored = true;
      }
    }
    if (!restored) {
      window.setSize(const Size(1400, 900).toNative(), false);
      window.center();
    }
    if (prefs.getBool(_keyMaximized) ?? false) window.maximize();

    window
      ..show()
      ..focus();

    _trackedWindow = window;
    window.addListener(_onWindowEvent);
  } catch (_) {
    // Pencere API'si bu platformda kullanılamıyorsa varsayılan pencereyle devam edilir.
    try {
      window
        ..show()
        ..focus();
    } catch (_) {}
  }
}

void _onWindowEvent(WindowEvent event) {
  if (event is! WindowMovedEvent &&
      event is! WindowResizedEvent &&
      event is! WindowMaximizedEvent &&
      event is! WindowRestoredEvent) {
    return;
  }
  // Sürükleme sırasında her karede prefs yazılmasın.
  _saveTimer?.cancel();
  _saveTimer = Timer(const Duration(milliseconds: 300), () {
    unawaited(_saveWindowState());
  });
}

Future<void> _saveWindowState() async {
  final window = _trackedWindow ?? WindowManager.instance.getCurrent();
  if (window == null) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    final maximized = window.isMaximized;
    await prefs.setBool(_keyMaximized, maximized);
    if (!maximized) {
      final pos = window.position.toOffset();
      final size = window.size.toSize();
      await prefs.setStringList(_keyBounds, [
        pos.dx.toStringAsFixed(0),
        pos.dy.toStringAsFixed(0),
        size.width.toStringAsFixed(0),
        size.height.toStringAsFixed(0),
      ]);
    }
  } catch (_) {}
}
