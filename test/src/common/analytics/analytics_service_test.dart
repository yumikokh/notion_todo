import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tanzaku_todo/src/common/analytics/analytics_service.dart';

class _FakeFirebaseAnalytics extends Fake implements FirebaseAnalytics {
  final events = <String, Map<String, Object>?>{};

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {
    events[name] = parameters;
  }
}

void main() {
  test('logErrorはFirebaseの予約語「error」をイベント名に使わない', () async {
    final firebase = _FakeFirebaseAnalytics();

    await AnalyticsService(firebase).logError(
      'validation_error',
      parameters: {'status_code': 400},
    );

    // 「error」はfirebase_analyticsがArgumentErrorを投げるため使えない
    expect(firebase.events.keys, ['app_error']);
    expect(firebase.events['app_error'], {
      'error_name': 'validation_error',
      'status_code': 400,
    });
  });
}
