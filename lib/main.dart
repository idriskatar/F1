import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app.dart';
import 'core/desktop_window.dart';

/// Masaüstü (Windows/Linux/macOS) ortamında mı çalışıyoruz?
bool get _isDesktop =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (_isDesktop) {
    // Masaüstünde sqflite'ı FFI arka ucuyla çalıştır (SQLite uygulamayla birlikte gelir).
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  runApp(const F1TrackerApp());
  if (_isDesktop) {
    // Pencere geometrisi ve başlık rengi masaüstü yardımcı modülünde yönetilir.
    unawaited(configureDesktopWindow());
  }
}
