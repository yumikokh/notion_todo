sealed class NotionErrorException implements Exception {
  static const String object = 'error';
  final int status;
  final String code;
  final String message;

  const NotionErrorException({
    required this.status,
    required this.code,
    required this.message,
  });

  /// Sentryにはこの文字列が送られるため、原因がわかるようにコードと理由を含める
  @override
  String toString() => 'NotionErrorException($status $code): $message';

  /// JSONレスポンスがエラーオブジェクトかどうかを判定
  static bool isErrorResponse(Map<String, dynamic> json) {
    return json['object'] == object;
  }

  factory NotionErrorException.fromJson(Map<String, dynamic> json) {
    if (!isErrorResponse(json)) {
      throw const FormatException('Invalid error response');
    }

    final status = json['status'] as int;
    final code = json['code'] as String;
    final message = json['message'] as String;

    return switch (status) {
      400 => NotionValidationException(code: code, message: message),
      404 => NotionInvalidException(code: code, message: message),
      _ => NotionUnknownException(
          status: status,
          code: code,
          message: message,
        ),
    };
  }
}

/// tokenが無効になった場合など
class NotionInvalidException extends NotionErrorException {
  const NotionInvalidException({required String code, required String message})
      : super(status: 404, code: code, message: message);
}

/// プロパティ名が変更になっている場合など
class NotionValidationException extends NotionErrorException {
  const NotionValidationException(
      {required String code, required String message})
      : super(status: 400, code: code, message: message);
}

/// 想定外のエラー
class NotionUnknownException extends NotionErrorException {
  const NotionUnknownException({
    required int status,
    required String code,
    required String message,
  }) : super(status: status, code: code, message: message);
}

/// 購入エラー
sealed class PurchaseErrorException implements Exception {
  final String message;

  const PurchaseErrorException({required this.message});

  @override
  String toString() => message;
}

class PurchaseAlreadyHasLifetimeSubscriptionException
    extends PurchaseErrorException {
  const PurchaseAlreadyHasLifetimeSubscriptionException()
      : super(message: 'すでに買い切りプランを購入しています');
}

class PurchaseNoActiveSubscriptionException extends PurchaseErrorException {
  const PurchaseNoActiveSubscriptionException()
      : super(message: 'アクティブなサブスクリプションがありません');
}

class PurchaseCancelledException extends PurchaseErrorException {
  const PurchaseCancelledException() : super(message: 'ユーザーが購入をキャンセルしました');
}

/// ネットワーク接続エラー
class NetworkConnectionException implements Exception {
  final String message;

  const NetworkConnectionException({
    this.message = 'ネットワーク接続がありません',
  });

  @override
  String toString() => message;
}

/// タイムアウトエラー
class TimeoutException implements Exception {
  final String message;

  const TimeoutException({
    this.message = '接続がタイムアウトしました',
  });

  @override
  String toString() => message;
}

/// バックグラウンドでの接続エラー（iOSがHTTP接続を閉じた場合など）
/// このエラーは一時的なものでユーザーに表示する必要がない
class BackgroundConnectionException implements Exception {
  final String message;

  const BackgroundConnectionException({
    this.message = 'バックグラウンドで接続が切断されました',
  });

  /// バックグラウンドでの一時的な接続エラーかどうかを判定
  /// - ClientException: 通信そのものの失敗（Read failed、Connection reset by peerなど）
  /// - Bad file descriptor: iOSが接続を閉じた場合
  /// - Connection closed: データ受信中に接続が切れた場合
  /// - Failed host lookup: DNS解決失敗（ネットワーク接続なし）
  /// - Network is unreachable: ネットワーク到達不可
  /// - No route to host: ホストへのルートなし
  /// - Broken pipe: 接続が切断された状態でSVG書き込みを試みた場合
  static bool isBackgroundConnectionError(Object error) {
    final errorString = error.toString().toLowerCase();
    return errorString.contains('clientexception') ||
        errorString.contains('bad file descriptor') ||
        errorString.contains('connection closed') ||
        errorString.contains('failed host lookup') ||
        errorString.contains('network is unreachable') ||
        errorString.contains('no route to host') ||
        errorString.contains('broken pipe') ||
        errorString.contains('socketexception');
  }

  @override
  String toString() => message;
}
