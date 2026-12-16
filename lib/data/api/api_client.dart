import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/storage/secure_storage_helper.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';
import '../../core/config/api_config.dart';
import '../../core/services/attachment_service.dart';
import '../../core/services/session_manager.dart';
import 'network_resilience.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

class ApiClient {
  late final Dio _dio;

  ApiClient() {
    _dio = Dio(BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: NetworkResilience.connectTimeout,
      receiveTimeout: NetworkResilience.receiveTimeout,
      sendTimeout: NetworkResilience.sendTimeout,
      headers: {
        'Accept': 'application/json',
      },
    ));

    _dio.interceptors.add(NetworkResilience.createInterceptor(_dio));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        options.baseUrl = ApiConfig.baseUrl;
        // Otomatis inject auth token jika belum ada di header dan tersedia di local storage
        if (options.headers['Authorization'] == null) {
          final token = await SafeSecureStorage.read('auth_token');
          if (token != null && token.isNotEmpty) {
            AttachmentService.setCachedToken(token);
            options.headers['Authorization'] = 'Bearer $token';
          }
        }
        return handler.next(options);
      },
      onError: (DioException e, handler) async {
        // Penanganan error global ramah pengguna
        String errorMessage = 'Terjadi kesalahan sistem';

        if (e.response?.statusCode == 401) {
          final data = e.response?.data;
          if (!SessionManager.isAuthEndpoint(e.requestOptions.path)) {
            await SessionManager.handleHttpUnauthorized(
              path: e.requestOptions.path,
              authorizationHeader: e.requestOptions.headers['Authorization'],
              responseData: data,
            );
            errorMessage = SessionManager.extractUnauthorizedMessage(data);
          } else {
            final rawMsg = (data is Map ? data['message'] : null)?.toString().trim();
            errorMessage = (rawMsg != null && rawMsg.isNotEmpty && rawMsg != 'Unauthenticated.')
                ? rawMsg
                : 'Email/username atau kata sandi salah.';
          }
        } else if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout) {
          errorMessage = 'Koneksi ke server habis (Timeout). Silakan coba lagi.';
        } else if (e.type == DioExceptionType.connectionError) {
          errorMessage = 'Tidak dapat terhubung ke server. Periksa jaringan Anda.';
        } else if (e.response != null) {
          final data = e.response?.data;
          if (e.response?.statusCode == 429) {
            final rawMsg = (data is Map ? data['message'] : null)?.toString().trim();
            if (rawMsg != null && rawMsg.isNotEmpty && rawMsg != 'Too Many Attempts.') {
              errorMessage = rawMsg;
            } else {
              errorMessage = 'Terlalu banyak permintaan. Silakan coba lagi sebentar lagi.';
            }
          } else if (data is Map && data.containsKey('message') && data['message'] != 'Unauthenticated.') {
            errorMessage = data['message'].toString();
          } else {
            switch (e.response?.statusCode) {
              case 400:
                errorMessage = 'Permintaan tidak valid.';
                break;
              case 403:
                errorMessage = 'Anda tidak memiliki hak akses.';
                break;
              case 404:
                errorMessage = 'Data tidak ditemukan di server.';
                break;
              case 500:
                errorMessage = 'Kesalahan server internal. Hubungi admin.';
                break;
            }
          }
        }

        final customException = DioException(
          requestOptions: e.requestOptions,
          response: e.response,
          type: e.type,
          error: errorMessage,
        );

        return handler.next(customException);
      },
    ));

    // Logger hanya saat debug mode (ringan tanpa spam log polling)
    if (kDebugMode) {
      _dio.interceptors.add(PrettyDioLogger(
        requestHeader: false,
        requestBody: true,
        responseBody: true,
        responseHeader: false,
        error: true,
        compact: true,
        maxWidth: 80,
        filter: (options, args) {
          final path = Uri.tryParse(options.path)?.path ?? options.path;
          if (path.endsWith('/notifications/unread-count') ||
              path.endsWith('/user/change-password') || path.endsWith('/login')) {
            return false;
          }
          return true;
        },
      ));
    }
  }

  Dio get dio => _dio;
}
