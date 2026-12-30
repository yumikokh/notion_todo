import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tanzaku_todo/src/notion/model/property.dart';
import 'package:tanzaku_todo/src/notion/model/task_database.dart';
import 'package:tanzaku_todo/src/notion/tasks/task_database_repository.dart';

import '../tasks/task_service_test.mocks.dart';

/// Notion側でデータベースの構成が変わったときに、保存済みの設定を追従させるテスト。
/// 追従に失敗すると古い名前のまま問い合わせ続け、400（validation_error）が返り続ける。
void main() {
  late MockNotionDatabaseApi api;
  late TaskDatabaseRepository repository;

  Map<String, dynamic> option(String id, String name) =>
      {'id': id, 'name': name, 'color': 'gray'};

  Map<String, dynamic> statusJson({bool hasInProgress = true}) => {
        'id': 'status_id',
        'name': 'Status',
        'type': 'status',
        'status': {
          'options': [
            option('todo', 'To-do'),
            if (hasInProgress) option('doing', 'Doing'),
            option('done', 'Done'),
          ],
          'groups': [
            {
              ...option('g1', 'To-do'),
              'option_ids': ['todo']
            },
            {
              ...option('g2', 'In progress'),
              'option_ids': [if (hasInProgress) 'doing']
            },
            {
              ...option('g3', 'Complete'),
              'option_ids': ['done']
            },
          ],
        },
      };

  Map<String, dynamic> selectJson(String name) => {
        'id': 'priority_id',
        'name': name,
        'type': 'select',
        'select': {
          'options': [option('high', 'High')]
        },
      };

  const relationJson = {
    'id': 'project_id',
    'name': 'Project',
    'type': 'relation',
    'relation': {'database_id': 'projects'},
  };

  Map<String, dynamic> databaseJson({
    bool hasDate = true,
    Map<String, dynamic>? status,
    Map<String, dynamic>? priority,
    Map<String, dynamic>? project,
  }) =>
      {
        'object': 'database',
        'id': 'db',
        'url': 'https://notion.so/db',
        'title': [
          {'plain_text': 'Tasks'}
        ],
        'properties': {
          'Name': {'id': 'title', 'name': 'Name', 'type': 'title', 'title': {}},
          if (hasDate)
            'Date': {'id': 'date_id', 'name': 'Date', 'type': 'date'},
          'Status': status ?? statusJson(),
          if (priority != null) 'Priority': priority,
          if (project != null) 'Project': project,
        },
      };

  StatusOption statusOption(String id, String name) =>
      StatusOption(id: id, name: name, color: NotionColor.gray);

  final saved = TaskDatabase(
    id: 'db',
    name: 'Tasks',
    title: TitleProperty(id: 'title', name: 'Name', title: ''),
    status: StatusCompleteStatusProperty(
      id: 'status_id',
      name: 'Status',
      status: (options: [], groups: []),
      todoOption: statusOption('todo', 'To-do'),
      inProgressOption: statusOption('doing', 'Doing'),
      completeOption: statusOption('done', 'Done'),
    ),
    date: DateProperty(id: 'date_id', name: 'Date'),
    priority: SelectProperty(
        id: 'priority_id', name: 'Priority', select: (options: [])),
    project: RelationProperty(id: 'project_id', name: 'Project', relation: {}),
  );

  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    api = MockNotionDatabaseApi();
    repository = TaskDatabaseRepository(notionDatabaseApi: api);
  });

  Future<TaskDatabase> update(Map<String, dynamic> latest) {
    when(api.fetchDatabaseById('db')).thenAnswer((_) async => latest);
    return repository.updateDatabaseWithLatestInfo(saved);
  }

  test('名前が変わったプロパティは新しい名前になる', () async {
    final result = await update(databaseJson(
        priority: selectJson('Importance'), project: relationJson));

    expect(result.priority?.name, 'Importance');
    expect(result.project?.name, 'Project');
  });

  test('任意のプロパティが削除されていても、残りの設定は更新される', () async {
    final result = await update(databaseJson());

    expect(result.priority, isNull);
    expect(result.project, isNull);
    expect(result.date.id, 'date_id');
    // 次回以降も古い設定に戻らないように保存されている
    expect((await repository.loadSetting())?.priority, isNull);
  });

  test('任意のプロパティの種類が変わっていたら、設定から外す', () async {
    final result = await update(databaseJson(
      priority: {'id': 'priority_id', 'name': 'Priority', 'type': 'number'},
      project: relationJson,
    ));

    expect(result.priority, isNull);
    expect(result.project, isNotNull);
  });

  test('進行中のステータスが削除されていたら、設定から外す', () async {
    final result = await update(databaseJson(
      status: statusJson(hasInProgress: false),
      priority: selectJson('Priority'),
      project: relationJson,
    ));

    final status = result.status as StatusCompleteStatusProperty;
    expect(status.inProgressOption, isNull);
    expect(status.todoOption?.id, 'todo');
    expect(status.completeOption?.id, 'done');
  });

  test('必須のプロパティが削除されていたら、保存済みの設定を書き換えない', () async {
    await repository.save(saved);

    await expectLater(
        update(databaseJson(hasDate: false)), throwsA(isA<Exception>()));

    expect((await repository.loadSetting())?.priority?.id, 'priority_id');
  });

  test('Notionがエラーを返したときは、保存済みの設定を書き換えない', () async {
    await repository.save(saved);

    await expectLater(
        update({
          'object': 'error',
          'status': 500,
          'code': 'internal_server_error',
          'message': 'error',
        }),
        throwsA(anything));

    expect((await repository.loadSetting())?.priority?.id, 'priority_id');
  });
}
