import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tanzaku_todo/src/common/error.dart';

void main() {
  group('NotionErrorException', () {
    test('isErrorResponseはエラーオブジェクトを正しく判定できる', () {
      final errorJson = {
        'object': 'error',
        'status': 400,
        'code': 'validation_error',
        'message': 'Validation error',
      };

      final nonErrorJson = {
        'object': 'page',
        'id': 'page-id',
      };

      expect(NotionErrorException.isErrorResponse(errorJson), true);
      expect(NotionErrorException.isErrorResponse(nonErrorJson), false);
    });

    test('fromJsonでNotionValidationExceptionが正しく生成される', () {
      final errorJson = {
        'object': 'error',
        'status': 400,
        'code': 'validation_error',
        'message': 'Validation error',
      };

      final exception = NotionErrorException.fromJson(errorJson);

      expect(exception, isA<NotionValidationException>());
      expect(exception.status, 400);
      expect(exception.code, 'validation_error');
      expect(exception.message, 'Validation error');
    });

    test('fromJsonでNotionInvalidExceptionが正しく生成される', () {
      final errorJson = {
        'object': 'error',
        'status': 404,
        'code': 'object_not_found',
        'message': 'Object not found',
      };

      final exception = NotionErrorException.fromJson(errorJson);

      expect(exception, isA<NotionInvalidException>());
      expect(exception.status, 404);
      expect(exception.code, 'object_not_found');
      expect(exception.message, 'Object not found');
    });

    test('fromJsonでNotionUnknownExceptionが正しく生成される', () {
      final errorJson = {
        'object': 'error',
        'status': 500,
        'code': 'internal_server_error',
        'message': 'Internal server error',
      };

      final exception = NotionErrorException.fromJson(errorJson);

      expect(exception, isA<NotionUnknownException>());
      expect(exception.status, 500);
      expect(exception.code, 'internal_server_error');
      expect(exception.message, 'Internal server error');
    });

    test('エラーでないJSONを渡すとFormatExceptionがスローされる', () {
      final nonErrorJson = {
        'object': 'page',
        'id': 'page-id',
      };

      expect(() => NotionErrorException.fromJson(nonErrorJson),
          throwsA(isA<FormatException>()));
    });
  });

  test('Notionのエラーは、コードと理由が文字列に含まれる', () {
    const exception = NotionValidationException(
        code: 'validation_error', message: 'Could not find sort property');

    // Sentryにはこの文字列が送られるため、原因がわかる内容にする
    expect(exception.toString(),
        'NotionErrorException(400 validation_error): Could not find sort property');
  });

  group('BackgroundConnectionException.isBackgroundConnectionError', () {
    test('HTTP通信そのものの失敗は、一時的な通信エラーとして扱う', () {
      for (final message in [
        'Read failed',
        'Connection reset by peer',
        "Can't assign requested address",
        'Connection closed before full header was received',
      ]) {
        expect(
            BackgroundConnectionException.isBackgroundConnectionError(
                http.ClientException(message)),
            isTrue,
            reason: message);
      }
    });

    test('Notionが返したエラーは、通信エラーとして扱わない', () {
      expect(
          BackgroundConnectionException.isBackgroundConnectionError(
              const NotionValidationException(
                  code: 'validation_error', message: 'Invalid request')),
          isFalse);
    });
  });
}
