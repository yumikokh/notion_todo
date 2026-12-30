import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// home_widget 0.9系は、saveWidgetDataにnullを渡すとiOS 27でクラッシュする
/// （NSNullをそのままUserDefaultsに書き込むため）。
/// Notion未接続での起動時などにnullを渡しているので、0.10.0以上を保つ。
void main() {
  test('home_widgetはnullの保存に対応した0.10.0以上である', () {
    final lock = File('pubspec.lock').readAsStringSync();
    final match = RegExp(r'\n  home_widget:\n(?:    .*\n)*?'
            r'    version: "(\d+)\.(\d+)\.(\d+)')
        .firstMatch(lock);

    expect(match, isNotNull, reason: 'pubspec.lockにhome_widgetがない');
    final major = int.parse(match!.group(1)!);
    final minor = int.parse(match.group(2)!);
    expect(major > 0 || minor >= 10, isTrue,
        reason: 'home_widget ${match.group(1)}.${match.group(2)}'
            '.${match.group(3)} はiOS 27でクラッシュする');
  });
}
