import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tanzaku_todo/src/common/analytics/analytics_service.dart';
import 'package:tanzaku_todo/src/common/error.dart';
import 'package:tanzaku_todo/src/common/snackbar/snackbar.dart';
import 'package:tanzaku_todo/src/notion/common/filter_type.dart';
import 'package:tanzaku_todo/src/notion/model/property.dart';
import 'package:tanzaku_todo/src/notion/model/task.dart';
import 'package:tanzaku_todo/src/notion/model/task_database.dart';
import 'package:tanzaku_todo/src/notion/tasks/task_repository.dart';
import 'package:tanzaku_todo/src/notion/tasks/task_viewmodel.dart';
import 'package:tanzaku_todo/src/settings/settings_viewmodel.dart';
import 'package:tanzaku_todo/src/settings/task_database/task_database_viewmodel.dart';

/// どのイベントを送っても失敗するAnalytics
class _BrokenAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async =>
      throw ArgumentError.value(name, 'name');
}

class _FakeTaskRepository extends Fake implements TaskRepository {
  Object? error;

  @override
  Future<bool> loadShowCompleted() async => false;

  @override
  Future<TaskResult> fetchTasks(FilterType filterType, bool hasCompleted,
      {String? startCursor}) async {
    if (error != null) throw error!;
    return TaskResult(
      tasks: [Task.temp(title: '牛乳を買う')],
      hasMore: false,
    );
  }
}

class _FakeTaskDatabaseViewModel extends TaskDatabaseViewModel {
  static int clearCount = 0;
  static String databaseId = 'db';

  @override
  Future<TaskDatabase?> build() async => TaskDatabase(
        id: databaseId,
        name: 'Tasks',
        title: TitleProperty(id: 'title', name: 'Name', title: ''),
        status: CheckboxCompleteStatusProperty(
            id: 'status', name: 'Done', checkbox: false),
        date: DateProperty(id: 'date', name: 'Date'),
      );

  @override
  Future<void> clear() async => clearCount++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final provider = taskViewModelProvider(filterType: FilterType.today);
  late _FakeTaskRepository repository;
  late ProviderContainer container;
  late List<SentryEvent> reported;
  late List<Object?> savedWidgetTasks;
  late List<String> badgeCalls;

  setUp(() async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({'language': 'ja'});
    _FakeTaskDatabaseViewModel.clearCount = 0;
    _FakeTaskDatabaseViewModel.databaseId = 'db';
    reported = [];
    savedWidgetTasks = [];
    badgeCalls = [];

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('home_widget'),
        (call) async {
      if (call.method == 'saveWidgetData' &&
          call.arguments['id'] == 'today_tasks') {
        savedWidgetTasks.add(call.arguments['data']);
      }
      return true;
    });
    messenger.setMockMethodCallHandler(
        const MethodChannel('g123k/flutter_app_badger'), (call) async {
      badgeCalls.add(call.method);
      return null;
    });

    await Sentry.init((options) {
      options.dsn = 'https://key@example.invalid/1';
      options.beforeSend = (event, hint) {
        reported.add(event);
        return null; // 実際には送信しない
      };
    });

    repository = _FakeTaskRepository();
    container = ProviderContainer(overrides: [
      analyticsServiceProvider
          .overrideWithValue(AnalyticsService(_BrokenAnalytics())),
      taskRepositoryProvider.overrideWith((ref) async => repository),
      taskDatabaseViewModelProvider
          .overrideWith(_FakeTaskDatabaseViewModel.new),
    ]);
    container.listen(snackbarProvider, (_, __) {});
    // 設定の読み込みを待つ
    container.read(settingsViewModelProvider);
    await pumpEventQueue();
  });

  tearDown(() async {
    container.dispose();
    await Sentry.close();
  });

  Future<List<String>> fetchTitles() async =>
      (await container.read(provider.future)).map((t) => t.title).toList();

  for (final message in [
    'Read failed',
    'Connection reset by peer',
    "Can't assign requested address",
  ]) {
    test('通信エラー（$message）では、前回のタスクとウィジェットを残す', () async {
      expect(await fetchTitles(), ['牛乳を買う']);
      await pumpEventQueue();
      final widgetSaves = savedWidgetTasks.length;
      final badgeUpdates = badgeCalls.length;

      repository.error = http.ClientException(
          message, Uri.parse('https://api.notion.com/v1/databases/db/query'));
      container.invalidate(provider);

      expect(await fetchTitles(), ['牛乳を買う']);
      await pumpEventQueue();
      expect(savedWidgetTasks.length, widgetSaves);
      expect(badgeCalls.length, badgeUpdates);
      expect(reported, isEmpty);
    });
  }

  test('データベース設定ごと再読み込みしたときの通信エラーでも、前回のタスクを残す', () async {
    expect(await fetchTitles(), ['牛乳を買う']);

    repository.error = http.ClientException('Read failed');
    container.invalidate(taskDatabaseViewModelProvider);

    expect(await fetchTitles(), ['牛乳を買う']);
  });

  test('別のデータベースに切り替えた直後の通信エラーでは、前のデータベースのタスクを残さない', () async {
    expect(await fetchTitles(), ['牛乳を買う']);

    _FakeTaskDatabaseViewModel.databaseId = 'other_db';
    repository.error = http.ClientException('Read failed');
    container.invalidate(taskDatabaseViewModelProvider);

    expect(await fetchTitles(), isEmpty);
    await pumpEventQueue();
    expect(savedWidgetTasks.last, '[]');
  });

  test('起動直後の通信エラーでは、ウィジェットを空で上書きしない', () async {
    repository.error = http.ClientException('Read failed');

    expect(await fetchTitles(), isEmpty);
    await pumpEventQueue();
    expect(savedWidgetTasks, isEmpty);
    expect(badgeCalls, isEmpty);
  });

  test('400エラーは理由つきで報告し、再設定を案内する（Analyticsの失敗に影響されない）', () async {
    repository.error = const NotionValidationException(
        code: 'validation_error',
        message: 'Could not find sort property with name or id: Priority');

    expect(await fetchTitles(), isEmpty);
    await pumpEventQueue();

    expect(container.read(provider).hasError, isFalse);
    expect(reported, hasLength(1));
    expect(reported.single.exceptions?.first.value,
        contains('Could not find sort property'));
    expect(container.read(snackbarProvider)?.message, contains('再設定が必要です'));
  });

  test('404エラーは再設定を案内し、Sentryには報告しない', () async {
    repository.error = const NotionInvalidException(
        code: 'object_not_found', message: 'Could not find database');

    expect(await fetchTitles(), isEmpty);
    await pumpEventQueue();

    expect(container.read(provider).hasError, isFalse);
    expect(_FakeTaskDatabaseViewModel.clearCount, 1);
    expect(container.read(snackbarProvider)?.message, contains('再設定が必要です'));
    expect(reported, isEmpty);
  });
}
