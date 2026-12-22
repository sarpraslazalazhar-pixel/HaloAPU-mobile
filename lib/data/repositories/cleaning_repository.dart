import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/config/api_config.dart';
import 'package:halo_apu_mobile/data/api/api_client.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_log_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_monitor_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_schedule_model.dart';
import 'package:http_parser/http_parser.dart';

final cleaningRepositoryProvider = Provider<CleaningRepository>((ref) {
  return CleaningRepository(ref.watch(apiClientProvider));
});

class CleaningRepository {
  final ApiClient _apiClient;

  CleaningRepository(this._apiClient);

  static String attachmentUrl(int attachmentId) {
    final base = ApiConfig.baseUrl.endsWith('/')
        ? ApiConfig.baseUrl.substring(0, ApiConfig.baseUrl.length - 1)
        : ApiConfig.baseUrl;
    return '$base/admin/cleaning/attachments/$attachmentId';
  }

  Future<Map<String, dynamic>> scanQr(
    String qrToken, {
    int? scheduleId,
  }) async {
    try {
      final response = await _apiClient.dio.post(
        '/admin/cleaning/scan',
        data: {
          'qr_token': qrToken,
          if (scheduleId != null) 'schedule_id': scheduleId,
        },
      );

      final raw = response.data is Map ? response.data['data'] : null;
      if (raw is! Map) {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': 'Respons pemindaian QR tidak valid.',
        };
      }

      return {
        'success': true,
        'statusCode': response.statusCode,
        'data': CleaningScanResult.fromJson(Map<String, dynamic>.from(raw)),
      };
    } on DioException catch (e) {
      return _mapDioError(e, fallback: 'Gagal memindai QR Code ruangan.');
    } catch (e) {
      return {'success': false, 'message': 'Terjadi kesalahan: $e'};
    }
  }

  Future<Map<String, dynamic>> submitChecklist({
    required int cleaningAreaId,
    required int cleaningScheduleId,
    required String scheduledDate,
    required String clientSubmissionId,
    required String scannedAt,
    required String completedAt,
    required bool isOfflineSubmission,
    String? notes,
    required List<Map<String, dynamic>> items,
    List<({String path, String fileName, int? cleaningTaskId})> photos =
        const [],
  }) async {
    try {
      final formMap = <String, dynamic>{
        'cleaning_area_id': cleaningAreaId,
        'cleaning_schedule_id': cleaningScheduleId,
        'scheduled_date': scheduledDate,
        'client_submission_id': clientSubmissionId,
        'scanned_at': scannedAt,
        'completed_at': completedAt,
        'is_offline_submission': isOfflineSubmission ? '1' : '0',
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        'items': jsonEncode(items),
      };

      final photoFiles = <MultipartFile>[];
      final photoTaskIds = <int?>[];

      for (final photo in photos) {
        final file = File(photo.path);
        if (!await file.exists()) continue;
        final isAvif = photo.fileName.toLowerCase().endsWith('.avif');
        photoFiles.add(
          await MultipartFile.fromFile(
            file.path,
            filename: photo.fileName,
            contentType: MediaType('image', isAvif ? 'avif' : 'webp'),
          ),
        );
        photoTaskIds.add(photo.cleaningTaskId);
      }

      if (photoFiles.isNotEmpty) {
        formMap['photos[]'] = photoFiles;
        formMap['photo_task_ids'] = jsonEncode(photoTaskIds);
      }

      final response = await _apiClient.dio.post(
        '/admin/cleaning/submit',
        data: FormData.fromMap(formMap),
        options: Options(contentType: 'multipart/form-data'),
      );

      final raw = response.data is Map ? response.data['data'] : null;
      return {
        'success': true,
        'statusCode': response.statusCode,
        'idempotentReplay':
            response.data is Map && response.data['idempotent_replay'] == true,
        'message': (response.data is Map ? response.data['message'] : null)
                ?.toString() ??
            'Hasil kebersihan berhasil dikirim.',
        'data': raw is Map
            ? CleaningLogModel.fromJson(Map<String, dynamic>.from(raw))
            : null,
      };
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final isRetryable = e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.response == null ||
          (status != null && status >= 500);

      final err = _mapDioError(e, fallback: 'Gagal mengirim hasil kebersihan.');
      return {
        ...err,
        'isRetryable': isRetryable,
      };
    } catch (e) {
      return {
        'success': false,
        'isRetryable': false,
        'message': 'Terjadi kesalahan: $e',
      };
    }
  }

  Future<Map<String, dynamic>> getMyToday({String? date}) async {
    try {
      final response = await _apiClient.dio.get(
        '/admin/cleaning/my-today',
        queryParameters: {
          if (date != null && date.isNotEmpty) 'date': date,
        },
      );

      final raw = response.data is Map ? response.data['data'] : null;
      if (raw is! Map) {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': 'Data jadwal hari ini tidak valid.',
        };
      }

      return {
        'success': true,
        'statusCode': response.statusCode,
        'data': CleaningTodayResponse.fromJson(Map<String, dynamic>.from(raw)),
      };
    } on DioException catch (e) {
      return _mapDioError(e, fallback: 'Gagal memuat jadwal kebersihan hari ini.');
    } catch (e) {
      return {'success': false, 'message': 'Terjadi kesalahan: $e'};
    }
  }

  Future<Map<String, dynamic>> getMonitor({
    String? date,
    String? dateFrom,
    String? dateTo,
    String? status,
    int? areaId,
    int? obAdminId,
    String? search,
  }) async {
    try {
      final params = <String, dynamic>{};
      if (date != null && date.isNotEmpty) params['date'] = date;
      if (dateFrom != null && dateFrom.isNotEmpty) params['date_from'] = dateFrom;
      if (dateTo != null && dateTo.isNotEmpty) params['date_to'] = dateTo;
      if (status != null && status.isNotEmpty) params['status'] = status;
      if (areaId != null) params['area_id'] = areaId;
      if (obAdminId != null) params['ob_admin_id'] = obAdminId;
      if (search != null && search.trim().isNotEmpty) {
        params['search'] = search.trim();
      }

      final response = await _apiClient.dio.get(
        '/admin/cleaning/monitor',
        queryParameters: params,
      );

      final raw = response.data is Map ? response.data['data'] : null;
      if (raw is! Map) {
        return {
          'success': false,
          'statusCode': response.statusCode,
          'message': 'Data monitoring tidak valid.',
        };
      }

      return {
        'success': true,
        'statusCode': response.statusCode,
        'data':
            CleaningMonitorResponse.fromJson(Map<String, dynamic>.from(raw)),
      };
    } on DioException catch (e) {
      return _mapDioError(e, fallback: 'Gagal memuat data monitoring kebersihan.');
    } catch (e) {
      return {'success': false, 'message': 'Terjadi kesalahan: $e'};
    }
  }

  Map<String, dynamic> _mapDioError(
    DioException e, {
    required String fallback,
  }) {
    final data = e.response?.data;
    String message = fallback;

    if (data is Map && data['message'] != null) {
      message = data['message'].toString();
    } else if (e.error != null && e.error.toString().trim().isNotEmpty) {
      message = e.error.toString();
    }

    return {
      'success': false,
      'statusCode': e.response?.statusCode,
      'message': message,
      'errorCode': data is Map ? data['error_code']?.toString() : null,
    };
  }
}
