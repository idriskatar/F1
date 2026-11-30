import 'package:f1_tracker/core/desktop_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('başlık rengi tema kimliğine göre seçilir', () {
    expect(titleBarBackground('dark'), const Color(0xFF090A0D));
    expect(titleBarBackground('pitwall'), const Color(0xFF07131B));
    expect(titleBarBackground('light'), const Color(0xFFFFFFFF));
    expect(titleBarBackground('bilinmeyen'), const Color(0xFF090A0D));

    expect(titleBarForeground('dark'), Colors.white);
    expect(titleBarForeground('pitwall'), Colors.white);
    expect(titleBarForeground('light'), const Color(0xFF111111));
  });
}
