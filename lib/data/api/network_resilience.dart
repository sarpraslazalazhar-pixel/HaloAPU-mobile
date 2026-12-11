import 'package:dio/dio.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';

/// Utilitas & interceptor ketahanan jaringan untuk koneksi lemah maupun offline.
///
/// Menjaga kenyamanan user dengan:
/// - Fast-fail saat perangkat benar-benar offline agar layar tidak macet menunggu timeout
/// - Retry otomatis bertahap (maksimal 2 kali) hanya untuk request idempoten (GET)
/// - Deteksi latensi lambat untuk menampilkan indikator jaringan lemah yang halus
class NetworkResilience {
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 18);
  static const Duration sendTimeout = Duration(seconds: 20);
  static const Duration uploadSendTimeout = Duration(seconds: 60);
  static const Duration uploadReceiveTimeout = Duration(seconds: 45);
  static const int maxGetRetries = 2;
  static const int slowThresholdMs = 4000;

  static const String offlineMessage =
      'Koneksi internet terputus. Menampilkan data tersimpan.';

  /// Mengembalikan `true` jika error berasal dari masalah jaringan/timeout/offline.
  static bool isNetworkFailure(Object? error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.unknown) {
        return true;
      }
      final code = error.response?.statusCode;
      if (code == 502 || code == 503 || code == 504) {
        return true;
      }
    }

    final text = error?.toString().toLowerCase() ?? '';
    return text.contains('koneksi') ||
        text.contains('jaringan') ||
        text.contains('terputus') ||
        text.contains('offline') ||
        text.contains('timeout') ||
        text.contains('tidak dapat terhubung') ||
        text.contains('socketexception') ||
        text.contains('failed host lookup');
  }

  static bool shouldRetryRequest(DioException err) {
    if (err.requestOptions.method.toUpperCase() != 'GET') return false;
    if (err.requestOptions.extra['noRetry'] == true) return false;
    if (!NetworkStatus.isOnline) return false;

    final retryCount = (err.requestOptions.extra['_retryCount'] as int?) ?? 0;
    if (retryCount >= maxGetRetries) return false;

    final isTransientType = err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout ||
        err.type == DioExceptionType.connectionError;

    final statusCode = err.response?.statusCode;
    final isTransientStatus =
        statusCode == 502 || statusCode == 503 || statusCode == 504;

    return isTransientType || isTransientStatus;
  }

  /// Interceptor bersama yang dapat dipasang pada [ApiClient] dan [TicketService].
  static InterceptorsWrapper createInterceptor(Dio dio) {
    return InterceptorsWrapper(
      onRequest: (options, handler) {
        options.extra['_reqStartMs'] = DateTime.now().millisecondsSinceEpoch;

        if (!NetworkStatus.isOnline &&
            options.extra['bypassOfflineGuard'] != true) {
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              error: offlineMessage,
              message: offlineMessage,
            ),
          );
        }

        return handler.next(options);
      },
      onResponse: (response, handler) {
        final startMs = response.requestOptions.extra['_reqStartMs'] as int?;
        if (startMs != null) {
          final elapsed = DateTime.now().millisecondsSinceEpoch - startMs;
          if (elapsed >= slowThresholdMs) {
            NetworkStatus.reportSlowOrWeakSignal();
          } else {
            NetworkStatus.reportFastSuccess();
          }
        }
        return handler.next(response);
      },
      onError: (err, handler) async {
        if (shouldRetryRequest(err)) {
          NetworkStatus.reportSlowOrWeakSignal();
          final attempt =
              ((err.requestOptions.extra['_retryCount'] as int?) ?? 0) + 1;
          err.requestOptions.extra['_retryCount'] = attempt;

          final delayMs = attempt == 1 ? 450 : 1000;
          await Future<void>.delayed(Duration(milliseconds: delayMs));

          try {
            final retriedResponse = await dio.fetch<dynamic>(err.requestOptions);
            return handler.resolve(retriedResponse);
          } on DioException catch (retriedErr) {
            return handler.next(retriedErr);
          }
        }

        if (err.type == DioExceptionType.connectionTimeout ||
            err.type == DioExceptionType.receiveTimeout ||
            err.type == DioExceptionType.sendTimeout ||
            err.type == DioExceptionType.connectionError) {
          NetworkStatus.reportSlowOrWeakSignal();
        }
        return handler.next(err);
      },
    );
  }
}
