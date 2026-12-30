import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tanzaku_todo/src/subscription/subscription_repository.dart';

void main() {
  group('isIgnorableError', () {
    PlatformException error(String code, String readableErrorCode) =>
        PlatformException(
          code: code,
          details: {'readableErrorCode': readableErrorCode},
        );

    test('通信できないときのエラーは報告しない', () {
      expect(
          SubscriptionRepository.isIgnorableError(error('10', 'NETWORK_ERROR')),
          isTrue);
      expect(
          SubscriptionRepository.isIgnorableError(
              error('35', 'OFFLINE_CONNECTION_ERROR')),
          isTrue);
    });

    test('それ以外のエラーは報告する', () {
      expect(
          SubscriptionRepository.isIgnorableError(
              error('16', 'UNKNOWN_BACKEND_ERROR')),
          isFalse);
      expect(
          SubscriptionRepository.isIgnorableError(Exception('x')), isFalse);
    });
  });
}
