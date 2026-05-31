import 'package:background_fetch/background_fetch.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_app_badger/flutter_app_badger.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tanzaku_todo/generated/app_localizations.dart';

import '../../notion/api/notion_task_api.dart';
import '../../notion/common/filter_type.dart';
import '../../settings/settings_service.dart';
import '../../widget/widget_service.dart';
import '../error.dart';
import '../notification/reminder_scheduler.dart';
import '../utils/notion_converter.dart';

/// バックグラウンドフェッチ処理を管理するサービスクラス
class BackgroundFetchService {
  /// BackgroundFetchの初期化
  static Future<void> initialize() async {
    try {
      // バックグラウンドフェッチの設定
      var status = await BackgroundFetch.configure(
        BackgroundFetchConfig(
          minimumFetchInterval: 15, // 15分間隔
          stopOnTerminate: false,
          enableHeadless: true,
          requiresBatteryNotLow: false,
          requiresCharging: false,
          requiresStorageNotLow: false,
          requiresDeviceIdle: false,
          startOnBoot: true,
        ),
        _onBackgroundFetch,
        _onBackgroundFetchTimeout,
      );
      print("[BackgroundFetch] configure success: $status");

      // バックグラウンドフェッチの開始
      BackgroundFetch.start();
    } catch (e, stackTrace) {
      // エラーコード1のPlatformExceptionは無視する（よくある例外で問題ない）
      if (e is PlatformException && e.code == '1') {
        print("[BackgroundFetch] Ignored expected PlatformException: $e");
        return;
      }

      print("[BackgroundFetch] configure error: $e");
      Sentry.captureException(e, stackTrace: stackTrace);
    }
  }

  /// バックグラウンドフェッチのコールバック
  static void _onBackgroundFetch(String taskId) async {
    print("[BackgroundFetch] Event received: $taskId");
    try {
      await _refreshTodayTasks();
    } catch (e, stackTrace) {
      // エラーコード1のPlatformExceptionは無視する
      if (e is PlatformException && e.code == '1') {
        print(
            "[BackgroundFetch] Ignored expected PlatformException in callback: $e");
      } else if (BackgroundConnectionException.isBackgroundConnectionError(e)) {
        // iOSがHTTP接続を閉じた場合のエラーは無視（リトライしても同じ状態の可能性が高い）
        print("[BackgroundFetch] Ignored Bad file descriptor error: $e");
      } else {
        print("[BackgroundFetch] Error refreshing tasks: $e");
        Sentry.captureException(e, stackTrace: stackTrace);
      }
    }
    BackgroundFetch.finish(taskId);
  }

  /// タイムアウト時のコールバック
  static void _onBackgroundFetchTimeout(String taskId) {
    print("[BackgroundFetch] TIMEOUT: $taskId");
    BackgroundFetch.finish(taskId);
  }

  /// ウィジェットはアプリとは別プロセスで動作するため、Riverpodを使わずに直接データを取得する
  static Future<void> _refreshTodayTasks() async {
    // ウィジェットの更新
    final widgetValue = await WidgetService.value;
    final accessToken = widgetValue.accessToken;
    final taskDatabase = widgetValue.taskDatabase;
    if (accessToken == null || taskDatabase == null) return;
    final repository = NotionTaskApi(accessToken, taskDatabase);
    final result = await repository.fetchPages(FilterType.today, true);
    final tasks = NotionConverter.convertToTasks(result, taskDatabase);
    await WidgetService.applyTasks(tasks);

    // バッジを更新
    final prefs = await SharedPreferences.getInstance();
    final showBadge = prefs.getBool('show_notification_badge') ?? true;
    if (showBadge) {
      final notCompletedCount = tasks.where((task) => !task.isCompleted).length;
      await FlutterAppBadger.updateBadgeCount(notCompletedCount);
    } else {
      await FlutterAppBadger.removeBadge();
    }

    // タスクリマインダーの洗い替え (有効時のみ)
    await _syncTaskReminders(prefs, tasks);

    print(
        "[BackgroundFetch] Tasks refreshed successfully: ${tasks.length} tasks");
  }

  /// バックグラウンドで起動されるため、Riverpod を使わず SharedPreferences から
  /// 直接設定を読んで [ReminderScheduler.syncTaskReminders] を呼ぶ。
  /// Pro 判定はアプリ側で設定変更時に行うため、ここでは enabled フラグだけ尊重する。
  static Future<void> _syncTaskReminders(
    SharedPreferences prefs,
    List tasks,
  ) async {
    try {
      final enabled =
          prefs.getBool(SettingsService.taskReminderEnabledSharedKey) ?? false;
      if (!enabled) return;

      final leadTimeName =
          prefs.getString(SettingsService.taskReminderLeadTimeSharedKey);
      final leadTime = TaskLeadTime.values.firstWhere(
        (e) => e.name == leadTimeName,
        orElse: () => TaskLeadTime.atDueTime,
      );

      final languageCode = prefs.getString('locale') ?? 'en';
      final l = await AppLocalizations.delegate.load(Locale(languageCode));

      await ReminderScheduler.defaultService().syncTaskReminders(
        tasks: tasks.cast(),
        enabled: true,
        leadTime: leadTime,
        l: l,
      );
    } catch (e, stackTrace) {
      print("[BackgroundFetch] syncTaskReminders failed: $e");
      Sentry.captureException(e, stackTrace: stackTrace);
    }
  }
}
