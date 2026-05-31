import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// 通知の許可状態
enum NotificationPermissionStatus {
  granted,
  denied,
  notDetermined,
}

/// flutter_local_notifications の薄いラッパー。
/// tz 初期化・権限要求・スケジュール/キャンセルの物理層を提供する。
/// ビジネスロジックは [ReminderScheduler] 側に置く。
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _tapPayloadController =
      StreamController<String>.broadcast();

  bool _initialized = false;

  /// 通知タップ時に payload を流す Stream。app 側でディープリンクに使用する。
  Stream<String> get onTapPayload => _tapPayloadController.stream;

  /// main.dart から一度だけ呼ぶ。
  /// タイムゾーンデータのロード、端末ローカルタイムゾーンの設定、プラグイン初期化。
  Future<void> initialize() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (e) {
      // 取得失敗時は UTC に倒す（DST 未考慮だが動作自体は継続できる）
      if (kDebugMode) {
        debugPrint('Failed to get local timezone: $e');
      }
    }

    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(iOS: iosInit);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onTap,
    );

    _initialized = true;
  }

  void _onTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) {
      _tapPayloadController.add(payload);
    }
  }

  /// iOS の通知権限をリクエスト。結果を返す。
  Future<bool> requestPermissions() async {
    final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final result = await iosPlugin?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
    return result ?? false;
  }

  /// iOS の通知権限状態を取得。
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final options = await iosPlugin?.checkPermissions();
    if (options == null) return NotificationPermissionStatus.notDetermined;
    if (options.isAlertEnabled == true) {
      return NotificationPermissionStatus.granted;
    }
    return NotificationPermissionStatus.denied;
  }

  /// 毎日指定時刻に繰り返す通知を予約する。
  /// iOS は発火時に文言を変更できないため、ここで渡した title/body が固定される。
  Future<void> scheduleDaily({
    required int id,
    required TimeOfDay time,
    required String title,
    required String body,
    String? payload,
  }) async {
    final scheduledAt = _nextInstanceOfTime(time);
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduledAt,
      _dailyDetails(),
      payload: payload,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// 指定日時に一度だけ通知する。タスク個別リマインダー (PR2) 用。
  Future<void> scheduleOneShot({
    required int id,
    required DateTime scheduledAt,
    required String title,
    required String body,
    String? payload,
  }) async {
    final tzDateTime = tz.TZDateTime.from(scheduledAt, tz.local);
    if (tzDateTime.isBefore(tz.TZDateTime.now(tz.local))) {
      // 過去の時刻はスケジュールしない
      return;
    }
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tzDateTime,
      _oneShotDetails(),
      payload: payload,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// 指定 id の通知をキャンセル。
  Future<void> cancel(int id) => _plugin.cancel(id);

  /// 指定範囲の id をまとめてキャンセル（洗い替え用）。
  Future<void> cancelInRange(int startInclusive, int endInclusive) async {
    final pending = await _plugin.pendingNotificationRequests();
    for (final p in pending) {
      if (p.id >= startInclusive && p.id <= endInclusive) {
        await _plugin.cancel(p.id);
      }
    }
  }

  /// 予約中の通知一覧（テスト/デバッグ用）。
  Future<List<PendingNotificationRequest>> pending() =>
      _plugin.pendingNotificationRequests();

  tz.TZDateTime _nextInstanceOfTime(TimeOfDay time) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  NotificationDetails _dailyDetails() {
    return const NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.active,
      ),
    );
  }

  NotificationDetails _oneShotDetails() {
    return const NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }
}
