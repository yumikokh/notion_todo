import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tanzaku_todo/generated/app_localizations_en.dart';
import 'package:tanzaku_todo/src/common/notification/reminder_scheduler.dart';
import 'package:tanzaku_todo/src/notion/model/task.dart';

void main() {
  group('ReminderSettings', () {
    test('同値判定が正しく動作する', () {
      const a = ReminderSettings(
        morningEnabled: true,
        morningTime: TimeOfDay(hour: 8, minute: 0),
        eveningEnabled: false,
        eveningTime: TimeOfDay(hour: 21, minute: 0),
      );
      const b = ReminderSettings(
        morningEnabled: true,
        morningTime: TimeOfDay(hour: 8, minute: 0),
        eveningEnabled: false,
        eveningTime: TimeOfDay(hour: 21, minute: 0),
      );
      const c = ReminderSettings(
        morningEnabled: false,
        morningTime: TimeOfDay(hour: 8, minute: 0),
        eveningEnabled: false,
        eveningTime: TimeOfDay(hour: 21, minute: 0),
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });

  group('ReminderScheduler.syncDailyReminders', () {
    late _FakeNotifier notifier;
    late ReminderScheduler scheduler;
    late AppLocalizationsEn l;

    setUp(() {
      notifier = _FakeNotifier();
      scheduler = ReminderScheduler(notifier);
      l = AppLocalizationsEn();
    });

    test('朝ONなら朝を予約、夜OFFなら夜をキャンセルする', () async {
      const settings = ReminderSettings(
        morningEnabled: true,
        morningTime: TimeOfDay(hour: 7, minute: 30),
        eveningEnabled: false,
        eveningTime: TimeOfDay(hour: 21, minute: 0),
      );

      await scheduler.syncDailyReminders(settings, l);

      expect(notifier.scheduled, hasLength(1));
      expect(notifier.scheduled.first.id, ReminderScheduler.idMorning);
      expect(notifier.scheduled.first.time.hour, 7);
      expect(notifier.scheduled.first.time.minute, 30);
      expect(notifier.scheduled.first.payload,
          ReminderScheduler.payloadMorning);

      expect(notifier.canceled, contains(ReminderScheduler.idEvening));
    });

    test('朝OFF・夜ONなら、朝をキャンセルして夜を予約する', () async {
      const settings = ReminderSettings(
        morningEnabled: false,
        morningTime: TimeOfDay(hour: 8, minute: 0),
        eveningEnabled: true,
        eveningTime: TimeOfDay(hour: 22, minute: 15),
      );

      await scheduler.syncDailyReminders(settings, l);

      expect(notifier.canceled, contains(ReminderScheduler.idMorning));
      expect(notifier.scheduled, hasLength(1));
      expect(notifier.scheduled.first.id, ReminderScheduler.idEvening);
      expect(notifier.scheduled.first.time.hour, 22);
      expect(notifier.scheduled.first.payload,
          ReminderScheduler.payloadEvening);
    });

    test('両方OFFなら両方キャンセルし、予約は発生しない', () async {
      const settings = ReminderSettings(
        morningEnabled: false,
        morningTime: TimeOfDay(hour: 8, minute: 0),
        eveningEnabled: false,
        eveningTime: TimeOfDay(hour: 21, minute: 0),
      );

      await scheduler.syncDailyReminders(settings, l);

      expect(notifier.scheduled, isEmpty);
      expect(
        notifier.canceled,
        containsAll(
            [ReminderScheduler.idMorning, ReminderScheduler.idEvening]),
      );
    });

    test('両方ONなら両方予約される', () async {
      const settings = ReminderSettings(
        morningEnabled: true,
        morningTime: TimeOfDay(hour: 6, minute: 0),
        eveningEnabled: true,
        eveningTime: TimeOfDay(hour: 20, minute: 0),
      );

      await scheduler.syncDailyReminders(settings, l);

      expect(notifier.scheduled, hasLength(2));
      expect(notifier.canceled, isEmpty);
      final ids = notifier.scheduled.map((e) => e.id).toSet();
      expect(
        ids,
        containsAll(
            {ReminderScheduler.idMorning, ReminderScheduler.idEvening}),
      );
    });

    test('cancelAll は朝と夜の両方をキャンセルする', () async {
      await scheduler.cancelAll();

      expect(
        notifier.canceled,
        containsAll(
            [ReminderScheduler.idMorning, ReminderScheduler.idEvening]),
      );
      expect(notifier.canceledRanges, isNotEmpty);
      expect(notifier.canceledRanges.first[0], ReminderScheduler.taskIdBase);
      expect(notifier.canceledRanges.first[1], ReminderScheduler.taskIdMax);
    });
  });

  group('ReminderScheduler.syncTaskReminders', () {
    late _FakeNotifier notifier;
    late ReminderScheduler scheduler;
    late AppLocalizationsEn l;
    final now = DateTime(2026, 4, 24, 9, 0); // 2026-04-24 09:00 固定

    setUp(() {
      notifier = _FakeNotifier();
      scheduler = ReminderScheduler(notifier);
      l = AppLocalizationsEn();
    });

    Task buildTask({
      required String id,
      required String title,
      required DateTime due,
      bool isAllDay = false,
      bool isCompleted = false,
    }) {
      return Task(
        id: id,
        title: title,
        status: TaskStatus.checkbox(checkbox: isCompleted),
        dueDate: TaskDate(
          start: NotionDateTime(datetime: due, isAllDay: isAllDay),
          end: null,
        ),
        url: null,
      );
    }

    test('enabled=false の場合は既存タスク通知を全キャンセルし、新規予約しない', () async {
      final tasks = [
        buildTask(
          id: 't1',
          title: 'Task 1',
          due: now.add(const Duration(hours: 2)),
        ),
      ];

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: false,
        leadTime: TaskLeadTime.oneHourBefore,
        l: l,
        now: now,
      );

      expect(notifier.canceledRanges, hasLength(1));
      expect(notifier.canceledRanges.first,
          [ReminderScheduler.taskIdBase, ReminderScheduler.taskIdMax]);
      expect(notifier.scheduledOneShots, isEmpty);
    });

    test('完了済みタスクはスケジュールしない', () async {
      final tasks = [
        buildTask(
          id: 't1',
          title: 'done',
          due: now.add(const Duration(hours: 2)),
          isCompleted: true,
        ),
        buildTask(
          id: 't2',
          title: 'pending',
          due: now.add(const Duration(hours: 2)),
        ),
      ];

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.atDueTime,
        l: l,
        now: now,
      );

      expect(notifier.scheduledOneShots, hasLength(1));
      expect(notifier.scheduledOneShots.first.body, 'pending');
    });

    test('dueDate がないタスクはスケジュールしない', () async {
      final taskNoDue = Task(
        id: 't_no_due',
        title: 'no due',
        status: const TaskStatus.checkbox(checkbox: false),
        dueDate: null,
        url: null,
      );

      await scheduler.syncTaskReminders(
        tasks: [taskNoDue],
        enabled: true,
        leadTime: TaskLeadTime.atDueTime,
        l: l,
        now: now,
      );

      expect(notifier.scheduledOneShots, isEmpty);
    });

    test('過去に通知時刻を迎えるタスクはスキップされる', () async {
      final tasks = [
        buildTask(
          id: 'past',
          title: 'past',
          due: now.subtract(const Duration(hours: 1)),
        ),
        buildTask(
          id: 'future',
          title: 'future',
          due: now.add(const Duration(hours: 2)),
        ),
      ];

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.atDueTime,
        l: l,
        now: now,
      );

      expect(notifier.scheduledOneShots, hasLength(1));
      expect(notifier.scheduledOneShots.first.body, 'future');
    });

    test('7日ウィンドウ外のタスクはスケジュールしない', () async {
      final tasks = [
        buildTask(
          id: 'within',
          title: 'within window',
          due: now.add(const Duration(days: 3)),
        ),
        buildTask(
          id: 'beyond',
          title: 'beyond window',
          due: now.add(const Duration(days: 8)),
        ),
      ];

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.atDueTime,
        l: l,
        now: now,
      );

      expect(notifier.scheduledOneShots, hasLength(1));
      expect(notifier.scheduledOneShots.first.body, 'within window');
    });

    test('上限 60 件まで dueDate 昇順でクリップされる', () async {
      final tasks = List.generate(
        100,
        (i) => buildTask(
          id: 't$i',
          title: 'Task $i',
          // 全て 7 日ウィンドウ内 (now+30min + i * 1min, 最大でも now+2:10)
          due: now.add(Duration(minutes: 30 + i)),
        ),
      );

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.atDueTime,
        l: l,
        now: now,
      );

      expect(notifier.scheduledOneShots, hasLength(60));
      // 昇順で最初の 60 件が採用される
      final bodies =
          notifier.scheduledOneShots.map((r) => r.body).toSet();
      for (var i = 0; i < 60; i++) {
        expect(bodies, contains('Task $i'));
      }
      for (var i = 60; i < 100; i++) {
        expect(bodies, isNot(contains('Task $i')));
      }
    });

    test('leadTime=oneHourBefore で通知時刻が 1 時間前になる', () async {
      final due = now.add(const Duration(hours: 3));
      final tasks = [
        buildTask(id: 't1', title: 'Task', due: due),
      ];

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.oneHourBefore,
        l: l,
        now: now,
      );

      expect(notifier.scheduledOneShots, hasLength(1));
      expect(
        notifier.scheduledOneShots.first.scheduledAt,
        due.subtract(const Duration(hours: 1)),
      );
    });

    test('isAllDay=true のタスクは leadTime に関係なく同日 9:00 に通知される', () async {
      final dueDay = DateTime(2026, 4, 25); // 終日 2026-04-25
      final tasks = [
        buildTask(
          id: 't1',
          title: 'All Day Task',
          due: dueDay,
          isAllDay: true,
        ),
      ];

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.fifteenMinBefore,
        l: l,
        now: now,
      );

      expect(notifier.scheduledOneShots, hasLength(1));
      expect(
        notifier.scheduledOneShots.first.scheduledAt,
        DateTime(2026, 4, 25, 9, 0),
      );
    });

    test('同じタスクを再度 sync しても冪等 (毎回 cancelInRange + 再予約)', () async {
      final tasks = [
        buildTask(
          id: 't1',
          title: 'Task 1',
          due: now.add(const Duration(hours: 2)),
        ),
      ];

      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.atDueTime,
        l: l,
        now: now,
      );
      await scheduler.syncTaskReminders(
        tasks: tasks,
        enabled: true,
        leadTime: TaskLeadTime.atDueTime,
        l: l,
        now: now,
      );

      // 各呼び出しで cancelInRange が走り、最終状態で 1 件のみ残る
      expect(notifier.canceledRanges, hasLength(2));
      expect(notifier.scheduledOneShots, hasLength(1));
    });
  });
}

class _FakeNotifier implements ReminderNotifier {
  final List<_ScheduleRecord> scheduled = [];
  final List<_OneShotRecord> scheduledOneShots = [];
  final List<int> canceled = [];
  final List<List<int>> canceledRanges = [];

  @override
  Future<void> cancel(int id) async {
    canceled.add(id);
  }

  @override
  Future<void> cancelInRange(int startInclusive, int endInclusive) async {
    canceledRanges.add([startInclusive, endInclusive]);
    scheduledOneShots.removeWhere(
        (r) => r.id >= startInclusive && r.id <= endInclusive);
  }

  @override
  Future<void> scheduleDaily({
    required int id,
    required TimeOfDay time,
    required String title,
    required String body,
    String? payload,
  }) async {
    scheduled.add(_ScheduleRecord(
      id: id,
      time: time,
      title: title,
      body: body,
      payload: payload,
    ));
  }

  @override
  Future<void> scheduleOneShot({
    required int id,
    required DateTime scheduledAt,
    required String title,
    required String body,
    String? payload,
  }) async {
    scheduledOneShots.add(_OneShotRecord(
      id: id,
      scheduledAt: scheduledAt,
      title: title,
      body: body,
      payload: payload,
    ));
  }
}

class _ScheduleRecord {
  _ScheduleRecord({
    required this.id,
    required this.time,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final TimeOfDay time;
  final String title;
  final String body;
  final String? payload;
}

class _OneShotRecord {
  _OneShotRecord({
    required this.id,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String? payload;
}
