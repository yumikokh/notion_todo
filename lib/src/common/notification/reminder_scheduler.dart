import 'package:flutter/material.dart';
import 'package:tanzaku_todo/generated/app_localizations.dart';

import '../../notion/model/task.dart';
import 'notification_service.dart';

/// タスク個別リマインダーのリードタイム（期限前にどのタイミングで通知するか）。
enum TaskLeadTime {
  /// 当日の朝 9:00 に通知（終日タスク向け）
  sameDayMorning,

  /// 期限時刻の 1 時間前
  oneHourBefore,

  /// 期限時刻の 15 分前
  fifteenMinBefore,

  /// 期限時刻ちょうど
  atDueTime,
}

/// リマインダー設定のスナップショット。
/// SettingsService が永続化する値をまとめて渡すためのイミュータブル DTO。
@immutable
class ReminderSettings {
  const ReminderSettings({
    required this.morningEnabled,
    required this.morningTime,
    required this.eveningEnabled,
    required this.eveningTime,
  });

  final bool morningEnabled;
  final TimeOfDay morningTime;
  final bool eveningEnabled;
  final TimeOfDay eveningTime;

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings &&
      morningEnabled == other.morningEnabled &&
      morningTime == other.morningTime &&
      eveningEnabled == other.eveningEnabled &&
      eveningTime == other.eveningTime;

  @override
  int get hashCode =>
      Object.hash(morningEnabled, morningTime, eveningEnabled, eveningTime);
}

/// 通知予約/キャンセルの最小 API。テストで差し替えるための narrow interface。
abstract class ReminderNotifier {
  Future<void> scheduleDaily({
    required int id,
    required TimeOfDay time,
    required String title,
    required String body,
    String? payload,
  });

  Future<void> scheduleOneShot({
    required int id,
    required DateTime scheduledAt,
    required String title,
    required String body,
    String? payload,
  });

  Future<void> cancel(int id);

  Future<void> cancelInRange(int startInclusive, int endInclusive);
}

/// NotificationService を [ReminderNotifier] として使えるようにするアダプタ。
class NotificationServiceReminderNotifier implements ReminderNotifier {
  NotificationServiceReminderNotifier(this._service);
  final NotificationService _service;

  @override
  Future<void> cancel(int id) => _service.cancel(id);

  @override
  Future<void> cancelInRange(int startInclusive, int endInclusive) =>
      _service.cancelInRange(startInclusive, endInclusive);

  @override
  Future<void> scheduleDaily({
    required int id,
    required TimeOfDay time,
    required String title,
    required String body,
    String? payload,
  }) =>
      _service.scheduleDaily(
        id: id,
        time: time,
        title: title,
        body: body,
        payload: payload,
      );

  @override
  Future<void> scheduleOneShot({
    required int id,
    required DateTime scheduledAt,
    required String title,
    required String body,
    String? payload,
  }) =>
      _service.scheduleOneShot(
        id: id,
        scheduledAt: scheduledAt,
        title: title,
        body: body,
        payload: payload,
      );
}

/// 設定値とタスク状態を NotificationService への API 呼び出しに落とし込むビジネスロジック層。
/// 「設定/タスク → 予約すべき通知一覧」を純関数的に導出する。
class ReminderScheduler {
  ReminderScheduler(this._notifier);

  /// NotificationService singleton を使うデフォルトコンストラクタ。
  factory ReminderScheduler.defaultService() =>
      ReminderScheduler(NotificationServiceReminderNotifier(
        NotificationService.instance,
      ));

  final ReminderNotifier _notifier;

  // 予約 id の割り当て
  //   1001, 1002: 定刻リマインダー (朝・夜)
  //   2000000 - 2999999: タスク個別リマインダー
  static const int idMorning = 1001;
  static const int idEvening = 1002;
  static const int taskIdBase = 2000000;
  static const int taskIdMax = 2999999;

  /// iOS の未配信通知の上限は 64 件。定刻 2 件を差し引き、余裕を持って 60 に clip。
  static const int maxTaskReminders = 60;

  /// タスクリマインダー対象とする期限までの期間。
  static const Duration taskLookaheadWindow = Duration(days: 7);

  static const String payloadMorning = 'reminder:daily:morning';
  static const String payloadEvening = 'reminder:daily:evening';
  static const String payloadTaskPrefix = 'reminder:task:';

  /// 現在の設定に合わせて朝/夜の定刻リマインダーを洗い替える。
  /// ON なら scheduleDaily、OFF なら cancel。設定変更時 / 言語変更時に呼ぶ。
  Future<void> syncDailyReminders(
    ReminderSettings settings,
    AppLocalizations l,
  ) async {
    if (settings.morningEnabled) {
      await _notifier.scheduleDaily(
        id: idMorning,
        time: settings.morningTime,
        title: l.morningReminderTitle,
        body: l.morningReminderBody,
        payload: payloadMorning,
      );
    } else {
      await _notifier.cancel(idMorning);
    }

    if (settings.eveningEnabled) {
      await _notifier.scheduleDaily(
        id: idEvening,
        time: settings.eveningTime,
        title: l.eveningReminderTitle,
        body: l.eveningReminderBody,
        payload: payloadEvening,
      );
    } else {
      await _notifier.cancel(idEvening);
    }
  }

  /// 全てのリマインダーをキャンセル（設定リセット等）。
  Future<void> cancelAll() async {
    await _notifier.cancel(idMorning);
    await _notifier.cancel(idEvening);
    await _notifier.cancelInRange(taskIdBase, taskIdMax);
  }

  /// タスク個別リマインダーを冪等に洗い替える。
  ///
  /// - 無効なら既存のタスク通知を全キャンセル
  /// - 有効なら既存を全キャンセル → 条件を満たすタスクを dueDate 昇順で最大 [maxTaskReminders] 件スケジュール
  ///
  /// スケジュール対象の条件:
  ///   1. 未完了
  ///   2. dueDate あり
  ///   3. leadTime を適用した通知時刻が現在以降
  ///   4. 通知時刻が [taskLookaheadWindow] 以内
  Future<void> syncTaskReminders({
    required List<Task> tasks,
    required bool enabled,
    required TaskLeadTime leadTime,
    required AppLocalizations l,
    DateTime? now,
  }) async {
    await _notifier.cancelInRange(taskIdBase, taskIdMax);
    if (!enabled) return;

    final currentTime = now ?? DateTime.now();
    final windowEnd = currentTime.add(taskLookaheadWindow);

    final candidates = <_ScheduleCandidate>[];
    for (final task in tasks) {
      if (task.isCompleted) continue;
      if (task.dueDate == null) continue;

      final notifyAt = _resolveNotifyAt(task.dueDate!, leadTime);
      if (notifyAt == null) continue;
      if (!notifyAt.isAfter(currentTime)) continue;
      if (notifyAt.isAfter(windowEnd)) continue;

      candidates.add(_ScheduleCandidate(task: task, notifyAt: notifyAt));
    }

    candidates.sort((a, b) => a.notifyAt.compareTo(b.notifyAt));

    final limited = candidates.take(maxTaskReminders);
    final usedIds = <int>{};
    for (final c in limited) {
      final id = _allocateTaskId(c.task.id, usedIds);
      usedIds.add(id);
      await _notifier.scheduleOneShot(
        id: id,
        scheduledAt: c.notifyAt,
        title: l.taskReminderTitle,
        body: c.task.title,
        payload: '$payloadTaskPrefix${c.task.id}',
      );
    }
  }

  /// dueDate と leadTime から通知時刻を導出する。
  /// 終日タスク (isAllDay) で leadTime が時刻依存の場合は、fallback として同日 9:00 を使う。
  static DateTime? _resolveNotifyAt(TaskDate dueDate, TaskLeadTime leadTime) {
    final start = dueDate.start.datetime.toLocal();
    final isAllDay = dueDate.start.isAllDay;

    if (isAllDay) {
      // 終日タスクは時刻情報を持たないので、当日朝 9:00 を通知時刻とする。
      return DateTime(start.year, start.month, start.day, 9, 0);
    }

    switch (leadTime) {
      case TaskLeadTime.sameDayMorning:
        return DateTime(start.year, start.month, start.day, 9, 0);
      case TaskLeadTime.oneHourBefore:
        return start.subtract(const Duration(hours: 1));
      case TaskLeadTime.fifteenMinBefore:
        return start.subtract(const Duration(minutes: 15));
      case TaskLeadTime.atDueTime:
        return start;
    }
  }

  /// タスク ID をハッシュして [taskIdBase] - [taskIdMax] の範囲にマップする。
  /// 衝突時は線形プロービングで空きを探す（最大 60 件なので実害は小さい）。
  static int _allocateTaskId(String taskId, Set<int> used) {
    const span = taskIdMax - taskIdBase + 1;
    var id = taskIdBase + (taskId.hashCode.abs() % span);
    while (used.contains(id)) {
      id = taskIdBase + ((id - taskIdBase + 1) % span);
    }
    return id;
  }
}

class _ScheduleCandidate {
  _ScheduleCandidate({required this.task, required this.notifyAt});
  final Task task;
  final DateTime notifyAt;
}
