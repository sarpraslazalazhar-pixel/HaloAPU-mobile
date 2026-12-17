import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:image_picker/image_picker.dart';
import '../storage/secure_storage_helper.dart';
import '../../domain/models/ticket_model.dart';
import '../../data/repositories/csat_repository.dart';
import '../config/api_config.dart';
import '../../data/api/network_resilience.dart';
import 'attachment_service.dart';
import 'cache_service.dart';
import 'session_manager.dart';

class TicketService {
  final Dio _dio;

  static Future<void>? _activePrewarm;

  static Dio _createDefaultDio() {
    return Dio(BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: NetworkResilience.connectTimeout,
      receiveTimeout: NetworkResilience.receiveTimeout,
      sendTimeout: NetworkResilience.sendTimeout,
      headers: {
        'Accept': 'application/json',
      },
    ));
  }

  TicketService({Dio? dio}) : _dio = dio ?? _createDefaultDio() {
    if (dio == null) {
      _dio.interceptors.add(NetworkResilience.createInterceptor(_dio));
    }
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await SafeSecureStorage.read('auth_token');
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        return handler.next(options);
      },
      onError: (DioException e, handler) async {
        if (e.response?.statusCode == 401) {
          await SessionManager.handleHttpUnauthorized(
            path: e.requestOptions.path,
            authorizationHeader: e.requestOptions.headers['Authorization'],
            responseData: e.response?.data,
          );
        }
        return handler.next(e);
      },
    ));
  }

  /// Ambil pesan error dari body response apa pun bentuknya (Map/List/String/HTML).
  static String _errorMessage(Object? data, String fallback) {
    if (data is Map) {
      final msg = data['message'];
      if (msg != null && msg.toString().trim().isNotEmpty) return msg.toString();
      final errors = data['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final first = errors.values.first;
        if (first is List && first.isNotEmpty) return first.first.toString();
        if (first != null && first.toString().trim().isNotEmpty) return first.toString();
      }
      return fallback;
    }
    if (data is String && data.trim().isNotEmpty) {
      final text = data.trim();
      // Body HTML/panjang (mis. halaman 500/419) tidak layak ditampilkan mentah.
      if (text.length > 120 || text.startsWith('<')) return fallback;
      return text;
    }
    return fallback;
  }

  /// Body response sebagai Map; body non-Map (HTML/teks) jadi Map kosong agar
  /// akses `['data']` tidak melempar `TypeError`.
  static Map<String, dynamic> _body(Response<dynamic> response) {
    final dynamic data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  Future<MultipartFile> _createMultipartFile(XFile file) {
    return AttachmentService.createMultipartFile(file);
  }

  // ============ SERVICES ============

  /// Mengekstrak `form_fields` yang terbundel di dalam respons `/services`
  /// agar seluruh skema form layanan langsung tersimpan untuk mode offline.
  static Future<void> seedEmbeddedFormFieldsCache(dynamic unitsData) async {
    if (unitsData is! List) return;
    for (final rawUnit in unitsData) {
      if (rawUnit is! Map) continue;
      final rawSubUnits = rawUnit['sub_units'];
      if (rawSubUnits is! List) continue;
      for (final rawSub in rawSubUnits) {
        if (rawSub is! Map) continue;
        final id = int.tryParse(rawSub['id']?.toString() ?? '');
        final fields = rawSub['form_fields'];
        if (id == null || id <= 0 || fields is! List) continue;
        await CacheService.put(
          CacheService.formFieldsKey(id),
          fields,
          ttlSeconds: 3600,
          maxRetentionSeconds: CacheService.catalogMaxRetentionSeconds,
        );
      }
    }
  }

  /// Mencari `form_fields` yang terbundel pada cache `services_catalog`.
  static List<dynamic>? findEmbeddedFormFields(int subUnitId) {
    final servicesRaw = CacheService.getStale(CacheService.servicesKey());
    if (servicesRaw is! List) return null;
    for (final rawUnit in servicesRaw) {
      if (rawUnit is! Map) continue;
      final rawSubUnits = rawUnit['sub_units'];
      if (rawSubUnits is! List) continue;
      for (final rawSub in rawSubUnits) {
        if (rawSub is! Map) continue;
        final id = int.tryParse(rawSub['id']?.toString() ?? '');
        if (id == subUnitId && rawSub['form_fields'] is List) {
          return rawSub['form_fields'] as List<dynamic>;
        }
      }
    }
    return null;
  }

  /// Get all service categories (Units with SubUnits), dengan cache SWR offline.
  Future<Map<String, dynamic>> getServices({bool forceRefresh = false}) async {
    final cacheKey = CacheService.servicesKey();
    if (!forceRefresh) {
      final cached = CacheService.getWithMeta(cacheKey, allowStale: false);
      if (cached != null && cached.data is List) {
        await seedEmbeddedFormFieldsCache(cached.data);
        return {'success': true, 'data': cached.data, 'isOffline': false};
      }
    }

    try {
      final response = await _dio.get(
        '/services',
        options: forceRefresh
            ? Options(extra: {'bypassOfflineGuard': true})
            : null,
      );
      final data = _body(response)['data'];
      if (data != null) {
        await CacheService.put(
          cacheKey,
          data,
          ttlSeconds: 3600,
          maxRetentionSeconds: CacheService.catalogMaxRetentionSeconds,
        );
        await seedEmbeddedFormFieldsCache(data);
      }
      return {'success': true, 'data': data, 'isOffline': false};
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (statusCode != 401) {
        final stale = CacheService.getStale(cacheKey);
        if (stale != null) {
          await seedEmbeddedFormFieldsCache(stale);
          return {'success': true, 'data': stale, 'isOffline': true};
        }
      }
      return {
        'success': false,
        'statusCode': statusCode,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(
                e.response?.data,
                NetworkResilience.isNetworkFailure(e)
                    ? NetworkResilience.offlineMessage
                    : 'Gagal mengambil layanan',
              ),
      };
    }
  }

  /// Get form fields for a specific sub unit, dengan cache SWR offline.
  Future<Map<String, dynamic>> getFormFields(
    int subUnitId, {
    bool forceRefresh = false,
  }) async {
    final cacheKey = CacheService.formFieldsKey(subUnitId);
    if (!forceRefresh) {
      final cached = CacheService.getWithMeta(cacheKey, allowStale: false);
      if (cached != null && cached.data is List) {
        return {'success': true, 'data': cached.data, 'isOffline': false};
      }
    }

    try {
      final response = await _dio.get(
        '/services/$subUnitId/fields',
        options: forceRefresh
            ? Options(extra: {'bypassOfflineGuard': true})
            : null,
      );
      final data = _body(response)['data'];
      if (data != null) {
        await CacheService.put(
          cacheKey,
          data,
          ttlSeconds: 3600,
          maxRetentionSeconds: CacheService.catalogMaxRetentionSeconds,
        );
      }
      return {'success': true, 'data': data, 'isOffline': false};
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (statusCode != 401) {
        final stale = CacheService.getStale(cacheKey) ??
            findEmbeddedFormFields(subUnitId);
        if (stale != null) {
          return {'success': true, 'data': stale, 'isOffline': true};
        }
      }
      return {
        'success': false,
        'statusCode': statusCode,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(
                e.response?.data,
                NetworkResilience.isNetworkFailure(e)
                    ? NetworkResilience.offlineMessage
                    : 'Gagal memuat form',
              ),
      };
    }
  }

  // ============ TICKETS ============

  Future<Map<String, dynamic>> getTickets({
    List<String>? statuses,
    String? dateFrom,
    String? dateTo,
    String? search,
    String? tab,
    String? loanStage,
    String? facilityType,
    String? facilityStage,
    int page = 1,
  }) async {
    try {
      final Map<String, dynamic> queryParameters = {
        'page': page,
        if (dateFrom != null) 'date_from': dateFrom,
        if (dateTo != null) 'date_to': dateTo,
        if (search != null && search.isNotEmpty) 'search': search,
        if (tab != null && tab.isNotEmpty) 'tab': tab,
        if (loanStage != null && loanStage.isNotEmpty) 'loan_stage': loanStage,
        if (facilityType != null && facilityType.isNotEmpty)
          'facility_type': facilityType,
        if (facilityStage != null && facilityStage.isNotEmpty)
          'facility_stage': facilityStage,
      };
      if (statuses != null && statuses.isNotEmpty) {
        queryParameters['status'] = statuses.join(',');
      }

      final response = await _dio.get('/tickets', queryParameters: queryParameters);
      return {
        'success': true,
        'data': _body(response)['data'],
        'meta': _body(response)['meta']
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(e.response?.data, 'Gagal mengambil tiket')
      };
    }
  }

  Future<Map<String, dynamic>> getTicketDetail(String id) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.get('/tickets/$cleanId');
      final body = _body(response);
      final data = body['data'];
      if (data is! Map) {
        return {
          'success': false,
          'message': _errorMessage(body, 'Respons detail tiket tidak valid'),
        };
      }
      return {'success': true, 'data': data};
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(e.response?.data, 'Gagal memuat tiket')
      };
    }
  }

  /// Create a new ticket with form_data and optional file attachments
  Future<Map<String, dynamic>> createTicket({
    required int subUnitId,
    required Map<String, dynamic> formData,
    String priority = 'normal',
    Map<String, List<XFile>>? attachments,
    String? idempotencyKey,
  }) async {
    try {
      final cleanIdempotencyKey = idempotencyKey?.trim();
      final Map<String, dynamic>? idempotencyHeaders =
          (cleanIdempotencyKey != null && cleanIdempotencyKey.isNotEmpty)
              ? {'X-Idempotency-Key': cleanIdempotencyKey}
              : null;

      final Map<String, dynamic> dataMap = {
        'sub_unit_id': subUnitId.toString(),
        'priority': priority,
        'form_data': jsonEncode(formData),
      };

      if (attachments != null && attachments.isNotEmpty) {
        final formDataObj = FormData.fromMap(dataMap);

        for (var entry in attachments.entries) {
          final fieldKey = entry.key;
          for (var file in entry.value) {
            final multipartFile = await _createMultipartFile(file);
            formDataObj.files.add(MapEntry(
              'attachments[$fieldKey][]',
              multipartFile,
            ));
          }
        }

        final response = await _dio.post(
          '/tickets',
          data: formDataObj,
          options: Options(
            headers: idempotencyHeaders,
            sendTimeout: NetworkResilience.uploadSendTimeout,
            receiveTimeout: NetworkResilience.uploadReceiveTimeout,
          ),
        );
        return {
          'success': true,
          'data': _body(response)['data'],
          'message': _body(response)['message']
        };
      } else {
        final response = await _dio.post(
          '/tickets',
          data: dataMap,
          options: idempotencyHeaders != null
              ? Options(headers: idempotencyHeaders)
              : null,
        );
        return {
          'success': true,
          'data': _body(response)['data'],
          'message': _body(response)['message']
        };
      }
    } on DioException catch (e) {
      final isNetErr = NetworkResilience.isNetworkFailure(e);
      String message = isNetErr ? NetworkResilience.offlineMessage : 'Gagal membuat tiket';
      final data = e.response?.data;
      if (data is Map) {
        if (data['message'] != null) {
          message = data['message'].toString();
        } else if (data['errors'] is Map) {
          final firstError = (data['errors'] as Map).values.first;
          if (firstError is List && firstError.isNotEmpty) {
            message = firstError.first.toString();
          }
        }
      } else if (data is String && data.isNotEmpty) {
        message = data.length > 100
            ? 'Terjadi kesalahan pada server (${e.response?.statusCode ?? 500})'
            : data;
      }
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'isNetworkError': isNetErr,
        'message': message,
      };
    } catch (e) {
      return {
        'success': false,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': 'Gagal membuat tiket: $e',
      };
    }
  }

  Future<Map<String, dynamic>> changeStatus(
    String id,
    String newStatus, {
    String? catatan,
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      if (attachments == null || attachments.isEmpty) {
        final response = await _dio.post(
          '/tickets/$cleanId/status',
          data: {
            'status': newStatus,
            if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
          },
        );
        final data = _body(response);
        final message = (data['message'] != null)
            ? data['message'].toString()
            : 'Status berhasil diperbarui';
        return {'success': true, 'message': message};
      } else {
        final formData = FormData.fromMap({
          'status': newStatus,
          if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
        });

        for (var file in attachments) {
          final multipartFile = await _createMultipartFile(file);
          formData.files.add(MapEntry('general_attachments[]', multipartFile));
        }

        final response = await _dio.post(
          '/tickets/$cleanId/status',
          data: formData,
          options: Options(
            sendTimeout: NetworkResilience.uploadSendTimeout,
            receiveTimeout: NetworkResilience.uploadReceiveTimeout,
          ),
        );
        final data = _body(response);
        final message = (data['message'] != null)
            ? data['message'].toString()
            : 'Status berhasil diperbarui';
        return {'success': true, 'message': message};
      }
    } on DioException catch (e) {
      String message = 'Gagal mengubah status';
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        message = data['message'].toString();
      } else if (data is String && data.isNotEmpty) {
        message = data.length > 100
            ? 'Terjadi kesalahan pada server (${e.response?.statusCode ?? 500})'
            : data;
      }
      return {
        'success': false,
        'message': message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal mengubah status: $e',
      };
    }
  }

  Future<Map<String, dynamic>> assignOperator(String id, int? adminId) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.post(
        '/tickets/$cleanId/assign',
        data: {'admin_id': adminId},
      );
      return {'success': true, 'data': _body(response)['data'], 'message': _body(response)['message']};
    } on DioException catch (e) {
      return {
        'success': false,
        'message': _errorMessage(e.response?.data, 'Gagal menugaskan operator')
      };
    }
  }

  Future<Map<String, dynamic>> replyTicket(
    String id,
    String note, {
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      if (attachments != null && attachments.isNotEmpty) {
        final formData = FormData.fromMap({
          'catatan': note,
        });

        for (var file in attachments) {
          final multipartFile = await _createMultipartFile(file);
          formData.files.add(MapEntry('attachments[]', multipartFile));
        }

        final response = await _dio.post(
          '/tickets/$cleanId/reply',
          data: formData,
          options: Options(
            sendTimeout: NetworkResilience.uploadSendTimeout,
            receiveTimeout: NetworkResilience.uploadReceiveTimeout,
          ),
        );
        return {'success': true, 'data': _body(response)['data']};
      } else {
        final response = await _dio.post(
          '/tickets/$cleanId/reply',
          data: {'catatan': note},
        );
        return {'success': true, 'data': _body(response)['data']};
      }
    } on DioException catch (e) {
      return {
        'success': false,
        'message': _errorMessage(e.response?.data, e.error?.toString() ?? 'Gagal membalas tiket')
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal membalas tiket: $e'
      };
    }
  }

  /// Edit an existing ticket reply comment
  Future<Map<String, dynamic>> editTicketReply(
    String id,
    int logId,
    String note,
  ) async {
    final trimmed = note.trim();
    if (trimmed.isEmpty) {
      return {'success': false, 'message': 'Komentar tidak boleh kosong.'};
    }
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.patch(
        '/tickets/$cleanId/reply/$logId',
        data: {'catatan': trimmed},
      );
      final body = _body(response);
      return {
        'success': true,
        'data': body['data'],
        'message': body['message']?.toString() ?? 'Komentar berhasil diperbarui',
      };
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      String fallback;
      if (statusCode == 403) {
        fallback = 'Anda tidak memiliki izin untuk mengedit komentar ini.';
      } else if (statusCode == 404) {
        fallback = 'Komentar atau tiket tidak ditemukan.';
      } else if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionError) {
        fallback = 'Koneksi bermasalah. Periksa jaringan Anda dan coba lagi.';
      } else {
        fallback = 'Gagal memperbarui komentar.';
      }
      return {
        'success': false,
        'message': _errorMessage(e.response?.data, fallback),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal memperbarui komentar: $e',
      };
    }
  }

  /// Cancel a ticket (only if status == 'open')
  Future<Map<String, dynamic>> cancelTicket(String id) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.patch('/tickets/$cleanId/cancel');
      return {
        'success': true,
        'message': _body(response)['message'],
        'data': _body(response)['data'],
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'message': _errorMessage(e.response?.data, 'Gagal membatalkan tiket')
      };
    }
  }

  Future<Map<String, dynamic>> cancelBooking(String id, {String? catatan}) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.patch(
        '/tickets/$cleanId/cancel-booking',
        data: {
          if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
        },
      );
      return {
        'success': true,
        'message': _body(response)['message'] ?? 'Booking berhasil dibatalkan',
        'data': _body(response)['data'],
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'message': _errorMessage(e.response?.data, 'Gagal membatalkan booking')
      };
    }
  }

  /// Accept the result of a solved ticket
  Future<Map<String, dynamic>> acceptResult(String id) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.post('/tickets/$cleanId/accept');
      final data = _body(response);
      final message = (data['message'] != null)
          ? data['message'].toString()
          : 'Hasil pekerjaan diterima';
      return {'success': true, 'message': message};
    } on DioException catch (e) {
      final data = e.response?.data;
      return {
        'success': false,
        'message': (data is Map ? data['message'] : null)?.toString() ?? 'Gagal menerima hasil'
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal menerima hasil: $e'};
    }
  }

  /// Request revision on a solved ticket
  Future<Map<String, dynamic>> requestRevision(
    String id,
    String note, {
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final Response<dynamic> response;
      if (attachments != null && attachments.isNotEmpty) {
        final formData = FormData.fromMap({
          'catatan': note,
        });

        for (var file in attachments) {
          final multipartFile = await _createMultipartFile(file);
          formData.files.add(MapEntry('attachments[]', multipartFile));
        }

        response = await _dio.post(
          '/tickets/$cleanId/revision',
          data: formData,
          options: Options(
            sendTimeout: NetworkResilience.uploadSendTimeout,
            receiveTimeout: NetworkResilience.uploadReceiveTimeout,
          ),
        );
      } else {
        response = await _dio.post(
          '/tickets/$cleanId/revision',
          data: {'catatan': note},
        );
      }
      final data = _body(response);
      final message = (data['message'] != null)
          ? data['message'].toString()
          : 'Permintaan revisi terkirim';
      return {'success': true, 'message': message};
    } on DioException catch (e) {
      String message = 'Gagal mengajukan revisi';
      final data = e.response?.data;
      if (data is Map) {
        if (data['message'] != null) {
          message = data['message'].toString();
        } else if (data['errors'] is Map && (data['errors'] as Map).isNotEmpty) {
          final firstError = (data['errors'] as Map).values.first;
          if (firstError is List && firstError.isNotEmpty) {
            message = firstError.first.toString();
          }
        }
      }
      return {'success': false, 'message': message};
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengajukan revisi: $e'};
    }
  }

  /// Submit CSAT rating for a ticket
  Future<Map<String, dynamic>> rateTicket(String id, int rating, {String? comment}) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.post(
        '/tickets/$cleanId/rate',
        data: {
          'rating': rating,
          if (comment != null && comment.isNotEmpty) 'komentar': comment,
        },
      );
      await CacheService.remove(CacheService.ticketDetailKey(cleanId));
      await CacheService.removeByPrefix('ticket_list_');
      await CsatRepository.removePendingFromCacheEntry(cleanId);
      return {'success': true, 'message': _body(response)['message']};
    } on DioException catch (e) {
      return {
        'success': false,
        'message': _errorMessage(e.response?.data, 'Gagal memberi rating')
      };
    }
  }

  Future<Map<String, dynamic>> getLoanRecipients({
    int? ticketId,
    String? search,
  }) async {
    try {
      final queryParameters = <String, dynamic>{
        if (ticketId != null) 'ticket_id': ticketId,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      };
      final response = await _dio.get(
        '/tickets/loan-recipients',
        queryParameters: queryParameters,
      );
      return {'success': true, 'data': _body(response)['data']};
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(e.response?.data, 'Gagal memuat daftar penerima alat'),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal memuat daftar penerima alat: $e',
      };
    }
  }

  Future<Map<String, dynamic>> serahkanAlat(
    String id, {
    int? penerimaUserId,
    required String kondisi,
    String? catatan,
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final formData = FormData.fromMap({
        'kondisi_serah': TicketModel.normalizeKondisiKey(kondisi),
        if (penerimaUserId != null) 'penerima_alat_user_id': penerimaUserId,
        if (catatan != null && catatan.trim().isNotEmpty)
          'catatan_serah': catatan.trim(),
      });

      if (attachments != null && attachments.isNotEmpty) {
        for (final file in attachments.take(3)) {
          final multipartFile = await _createMultipartFile(file);
          formData.files.add(MapEntry('lampiran[]', multipartFile));
        }
      }

      final response = await _dio.post(
        '/tickets/$cleanId/serahkan-alat',
        data: formData,
        options: Options(
          sendTimeout: NetworkResilience.uploadSendTimeout,
          receiveTimeout: NetworkResilience.uploadReceiveTimeout,
        ),
      );
      final body = _body(response);
      return {
        'success': true,
        'data': body['data'],
        'message': body['message'] ?? 'Alat berhasil ditandai sudah diserahkan',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(e.response?.data, 'Gagal menandai serah-terima alat'),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal menandai serah-terima alat: $e',
      };
    }
  }

  Future<Map<String, dynamic>> laporKembaliAlat(
    String id, {
    String? catatan,
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final formData = FormData.fromMap({
        if (catatan != null && catatan.trim().isNotEmpty)
          'catatan_pengajuan_kembali': catatan.trim(),
      });

      if (attachments != null && attachments.isNotEmpty) {
        for (final file in attachments.take(3)) {
          final multipartFile = await _createMultipartFile(file);
          formData.files.add(MapEntry('lampiran[]', multipartFile));
        }
      }

      final response = await _dio.post(
        '/tickets/$cleanId/lapor-kembali-alat',
        data: formData,
        options: Options(
          sendTimeout: NetworkResilience.uploadSendTimeout,
          receiveTimeout: NetworkResilience.uploadReceiveTimeout,
        ),
      );
      final body = _body(response);
      return {
        'success': true,
        'data': body['data'],
        'message': body['message'] ??
            'Laporan pengembalian alat berhasil dikirim. Menunggu konfirmasi operator.',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(
                e.response?.data,
                'Gagal mengirim laporan pengembalian alat',
              ),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal mengirim laporan pengembalian alat: $e',
      };
    }
  }

  Future<Map<String, dynamic>> kembalikanAlat(
    String id, {
    required String kondisi,
    String? catatan,
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final formData = FormData.fromMap({
        'kondisi_kembali': TicketModel.normalizeKondisiKey(kondisi),
        if (catatan != null && catatan.trim().isNotEmpty)
          'catatan_kembali': catatan.trim(),
      });

      if (attachments != null && attachments.isNotEmpty) {
        for (final file in attachments.take(3)) {
          final multipartFile = await _createMultipartFile(file);
          formData.files.add(MapEntry('lampiran[]', multipartFile));
        }
      }

      final response = await _dio.post(
        '/tickets/$cleanId/kembalikan-alat',
        data: formData,
        options: Options(
          sendTimeout: NetworkResilience.uploadSendTimeout,
          receiveTimeout: NetworkResilience.uploadReceiveTimeout,
        ),
      );
      final body = _body(response);
      return {
        'success': true,
        'data': body['data'],
        'message': body['message'] ?? 'Alat berhasil dikembalikan',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(e.response?.data, 'Gagal menandai pengembalian alat'),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal menandai pengembalian alat: $e',
      };
    }
  }

  /// Edit formulir tiket oleh admin (form_data + prioritas + alasan).
  Future<Map<String, dynamic>> updateTicketForm(
    String id, {
    required Map<String, dynamic> formData,
    String? priority,
    required String reason,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.patch('/tickets/$cleanId/form', data: {
        'form_data': formData,
        if (priority != null && priority.isNotEmpty) 'priority': priority,
        'edit_reason': reason,
      });
      return {
        'success': true,
        'message': _body(response)['message'] ?? 'Formulir tiket berhasil diperbarui',
        'data': _body(response)['data'],
        'editHistories': _body(response)['editHistories'],
      };
    } on DioException catch (e) {
      final data = e.response?.data;
      String message = 'Gagal menyimpan perubahan formulir';
      if (data is Map) {
        if (data['message'] != null) {
          message = data['message'].toString();
        } else if (data['errors'] is Map && (data['errors'] as Map).isNotEmpty) {
          final firstError = (data['errors'] as Map).values.first;
          if (firstError is List && firstError.isNotEmpty) {
            message = firstError.first.toString();
          }
        }
      }
      return {'success': false, 'message': message};
    }
  }

  Future<Map<String, dynamic>> resumeWork(String id) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.post('/tickets/$cleanId/resume-work');
      final data = _body(response);
      return {
        'success': true,
        'message': data['message'] ?? 'Tiket dilanjutkan',
        'data': data['data'],
      };
    } on DioException catch (e) {
      return {'success': false, 'message': _errorMessage(e.response?.data, 'Gagal melanjutkan tiket')};
    }
  }

  Future<Map<String, dynamic>> finishBookingEarly(
    String id, {
    String? catatan,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.post(
        '/tickets/$cleanId/finish-booking',
        data: {
          if (catatan != null && catatan.trim().isNotEmpty)
            'catatan': catatan.trim(),
        },
      );
      final body = _body(response);
      return {
        'success': true,
        'data': body['data'],
        'message': body['message'] ??
            'Pemakaian ruangan berhasil diselesaikan. Ruangan kini Tersedia di Live Monitor.',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(
                e.response?.data,
                'Gagal menyelesaikan pemakaian ruangan',
              ),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal menyelesaikan pemakaian ruangan: $e',
      };
    }
  }

  Future<Map<String, dynamic>> confirmBooking(
    String id, {
    required String confirmationType,
    String? catatan,
  }) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.post(
        '/tickets/$cleanId/confirm-booking',
        data: {
          'confirmation_type': confirmationType,
          if (catatan != null && catatan.trim().isNotEmpty)
            'catatan': catatan.trim(),
        },
      );
      final body = _body(response);
      return {
        'success': true,
        'data': body['data'],
        'message': body['message'] ??
            'Informasi konfirmasi booking berhasil dikirim ke petugas / Admin GA.',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'message': e.response?.statusCode == 401
            ? SessionManager.extractUnauthorizedMessage(e.response?.data)
            : _errorMessage(
                e.response?.data,
                'Gagal mengirim informasi konfirmasi booking',
              ),
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Gagal mengirim informasi konfirmasi booking: $e',
      };
    }
  }

  Future<Map<String, dynamic>> updatePriority(String id, String priority) async {
    try {
      final cleanId = id.replaceAll('-', '');
      final response = await _dio.patch('/tickets/$cleanId/priority', data: {
        'priority': priority,
      });
      return {'success': true, 'message': _body(response)['message'] ?? 'Prioritas berhasil diubah'};
    } on DioException catch (e) {
      return {'success': false, 'message': _errorMessage(e.response?.data, 'Gagal mengubah prioritas')};
    }
  }

  /// Mengisi cache katalog layanan dan field form dinamis secara bertahap
  /// agar pembuatan tiket tetap berjalan lancar saat pengguna kehilangan jaringan.
  Future<void> prewarmOfflineCatalog() {
    if (!NetworkStatus.isOnline) {
      return Future<void>.value();
    }
    if (_activePrewarm != null) {
      return _activePrewarm!;
    }

    final future = _runPrewarmOfflineCatalog().whenComplete(() {
      _activePrewarm = null;
    });
    _activePrewarm = future;
    return future;
  }

  Future<void> _runPrewarmOfflineCatalog() async {
    try {
      final servicesRes = await getServices();
      if (servicesRes['success'] != true || servicesRes['data'] is! List) {
        return;
      }

      final units = servicesRes['data'] as List;
      final missingSubUnitIds = <int>[];
      for (final rawUnit in units) {
        if (rawUnit is! Map) continue;
        final rawSubUnits = rawUnit['sub_units'];
        if (rawSubUnits is! List) continue;
        for (final rawSub in rawSubUnits) {
          if (rawSub is! Map) continue;
          final id = int.tryParse(rawSub['id']?.toString() ?? '');
          if (id == null || id <= 0) continue;
          final fresh = CacheService.getWithMeta(
            CacheService.formFieldsKey(id),
            allowStale: false,
          );
          if (fresh == null && !missingSubUnitIds.contains(id)) {
            missingSubUnitIds.add(id);
          }
        }
      }

      const batchSize = 2;
      for (var i = 0; i < missingSubUnitIds.length; i += batchSize) {
        if (!NetworkStatus.isOnline) break;
        final end = (i + batchSize < missingSubUnitIds.length)
            ? i + batchSize
            : missingSubUnitIds.length;
        final chunk = missingSubUnitIds.sublist(i, end);
        await Future.wait(chunk.map((id) => getFormFields(id)));
      }
    } catch (_) {
      // Pre-warm bersifat opsional; jangan ganggu UI bila gagal
    }
  }
}
