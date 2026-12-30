import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// iOS 27 SDKでビルドしたアプリは、UISceneライフサイクルに対応していないと
/// 起動時にクラッシュする。設定が外れたことにビルド前に気づけるようにする。
void main() {
  group('iOSのUISceneライフサイクル設定', () {
    late String infoPlist;
    late String appDelegate;

    setUpAll(() {
      infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
      appDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    });

    test('Info.plistにシーンの設定がある', () {
      expect(infoPlist, contains('<key>UIApplicationSceneManifest</key>'));
      expect(
        infoPlist,
        matches(RegExp(r'<key>UISceneDelegateClassName</key>\s*'
            r'<string>FlutterSceneDelegate</string>')),
      );
      expect(
        infoPlist,
        matches(RegExp(r'<key>UISceneStoryboardFile</key>\s*'
            r'<string>Main</string>')),
      );
    });

    test('プラグインの登録はFlutterエンジンの初期化後に行う', () {
      expect(appDelegate, contains('FlutterImplicitEngineDelegate'));
      expect(
        appDelegate,
        contains('GeneratedPluginRegistrant.register('
            'with: engineBridge.pluginRegistry)'),
      );
      // didFinishLaunchingの時点ではエンジンがまだ存在しない
      expect(
        appDelegate,
        isNot(contains('GeneratedPluginRegistrant.register(with: self)')),
      );
    });
  });
}
