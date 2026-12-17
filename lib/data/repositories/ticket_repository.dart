import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../api/api_client.dart';
import '../api/network_resilience.dart';
import '../../domain/models/ticket_model.dart';
import '../../core/services/attachment_service.dart';
import '../../core/services/cache_service.dart';
import '../../core/services/ticket_service.dart';

final ticketRepositoryProvider = Provider<TicketRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return TicketRepository(apiClient);
});

class TicketRepository {
  final ApiClient _apiClient;

  TicketRepository(this._apiClient);

  /// Fetch user's tickets with optional status filter and pagination.
  Future<List<TicketModel>> getTickets({
    String? status,
    String? tab,
    String? loanStage,
    String? facilityType,
    String? facilityStage,
    String? search,
    int page = 1,
    int perPage = 15,
  }) async {
    final cacheKey = CacheService.ticketListKey(
      tab: tab,
      loanStage: loanStage,
      facilityType: facilityType,
      facilityStage: facilityStage,
      status: status,
      search: search,
      page: page,
    );
    try {
      final params = <String, dynamic>{
        'page': page,
        'per_page': perPage,
      };
      if (status != null && status.isNotEmpty) {
        params['status'] = status;
      }
      if (tab != null && tab.isNotEmpty) {
        params['tab'] = tab;
      }
      if (loanStage != null && loanStage.isNotEmpty) {
        params['loan_stage'] = loanStage;
      }
      if (facilityType != null && facilityType.isNotEmpty) {
        params['facility_type'] = facilityType;
      }
      if (facilityStage != null && facilityStage.isNotEmpty) {
        params['facility_stage'] = facilityStage;
      }
      if (search != null && search.isNotEmpty) {
        params['search'] = search;
      }

      final response = await _apiClient.dio.get('/tickets', queryParameters: params);
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data['data'] ?? response.data;
        await CacheService.put(cacheKey, data, ttlSeconds: 300);
        return data.map((json) => TicketModel.safeFromJson(json)).toList();
      } else {
        throw Exception('Gagal memuat tiket');
      }
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 401) rethrow;
      final cached = CacheService.getStale(cacheKey);
      if (cached != null) {
        final List<dynamic> data = cached is List ? cached : [];
        return data.map((json) => TicketModel.safeFromJson(json)).toList();
      }
      throw Exception('Gagal memuat tiket: $e');
    }
  }

  /// Fetch a single ticket by ID with full details.
  Future<Map<String, dynamic>> getTicketDetail(String id) async {
    final cleanId = id.replaceAll('-', '');
    final cacheKey = CacheService.ticketDetailKey(cleanId);
    try {
      final response = await _apiClient.dio.get('/tickets/$cleanId');
      if (response.statusCode == 200) {
        final data = response.data['data'];
        await CacheService.put(cacheKey, data, ttlSeconds: 120);
        return data;
      } else {
        throw Exception('Gagal memuat detail tiket');
      }
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 401) rethrow;
      final cached = CacheService.getStale(cacheKey);
      if (cached != null) {
        return Map<String, dynamic>.from(cached);
      }
      throw Exception('Gagal memuat detail tiket: $e');
    }
  }

  /// Fetch ticket by ID as TicketModel (simplified).
  Future<TicketModel> getTicketById(String id) async {
    final cleanId = id.replaceAll('-', '');
    final cacheKey = CacheService.ticketDetailKey(cleanId);
    try {
      final response = await _apiClient.dio.get('/tickets/$cleanId');
      if (response.statusCode == 200) {
        final data = response.data['data'] ?? response.data;
        await CacheService.put(cacheKey, data, ttlSeconds: 120);
        return TicketModel.safeFromJson(data);
      } else {
        throw Exception('Gagal memuat tiket');
      }
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 401) rethrow;
      final cached = CacheService.getStale(cacheKey);
      if (cached != null) {
        return TicketModel.safeFromJson(cached);
      }
      throw Exception('Gagal memuat tiket: $e');
    }
  }

  /// Fetch services (units + sub-units).
  Future<List<dynamic>> getServices() async {
    final cacheKey = CacheService.servicesKey();
    try {
      final response = await _apiClient.dio.get('/services');
      if (response.statusCode == 200) {
        final data = response.data['data'] ?? response.data;
        await CacheService.put(cacheKey, data, ttlSeconds: 86400);
        await TicketService.seedEmbeddedFormFieldsCache(data);
        return data;
      } else {
        throw Exception('Gagal memuat layanan');
      }
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 401) rethrow;
      final cached = CacheService.getStale(cacheKey);
      if (cached != null) {
        await TicketService.seedEmbeddedFormFieldsCache(cached);
        return cached is List ? cached : [cached];
      }
      throw Exception('Gagal memuat layanan: $e');
    }
  }

  /// Fetch form fields for a specific sub-unit.
  Future<List<dynamic>> getFormFields(int subUnitId) async {
    final cacheKey = CacheService.formFieldsKey(subUnitId);
    try {
      final response = await _apiClient.dio.get('/services/$subUnitId/fields');
      if (response.statusCode == 200) {
        final data = response.data['data'] ?? response.data;
        await CacheService.put(cacheKey, data, ttlSeconds: 86400);
        return data;
      } else {
        throw Exception('Gagal memuat form fields');
      }
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 401) rethrow;
      final cached =
          CacheService.getStale(cacheKey) ?? TicketService.findEmbeddedFormFields(subUnitId);
      if (cached != null) {
        return cached is List ? cached : [cached];
      }
      throw Exception('Gagal memuat form fields: $e');
    }
  }

  /// Create a new ticket.
  Future<TicketModel> createTicket(Map<String, dynamic> ticketData, {Map<String, List<String>>? attachments}) async {
    try {
      // If we have attachments, we use FormData
      if (attachments != null && attachments.isNotEmpty) {
        // Convert form_data to JSON string for the backend
        if (ticketData['form_data'] != null) {
           ticketData['form_data'] = jsonEncode(ticketData['form_data']);
        }
        
        final formData = FormData.fromMap(ticketData);
        
        for (var entry in attachments.entries) {
          final fieldId = entry.key;
          for (var path in entry.value) {
            try {
              formData.files.add(MapEntry(
                'attachments[$fieldId][]',
                await MultipartFile.fromFile(path, filename: path.split('/').last),
              ));
            } catch (e) {
              // Mock file for testing
              formData.files.add(MapEntry(
                'attachments[$fieldId][]',
                MultipartFile.fromString('Mock file content', filename: path.split('/').last),
              ));
            }
          }
        }
        
        final response = await _apiClient.dio.post(
          '/tickets',
          data: formData,
        );
        if (response.statusCode == 201 || response.statusCode == 200) {
          await CacheService.removeByPrefix('ticket_list_');
          return TicketModel.safeFromJson(response.data['data'] ?? response.data);
        } else {
          throw Exception('Gagal membuat tiket');
        }
      } else {
        // No attachments, send normal JSON
        final response = await _apiClient.dio.post(
          '/tickets',
          data: ticketData,
        );
        if (response.statusCode == 201 || response.statusCode == 200) {
          await CacheService.removeByPrefix('ticket_list_');
          return TicketModel.safeFromJson(response.data['data'] ?? response.data);
        } else {
          throw Exception('Gagal membuat tiket');
        }
      }
    } catch (e) {
      throw Exception('Gagal membuat tiket: $e');
    }
  }

  /// Reply to a ticket.
  Future<Map<String, dynamic>> replyTicket(String ticketId, String message, {List<String>? attachmentPaths}) async {
    try {
      final formData = FormData.fromMap({
        'catatan': message,
      });

      if (attachmentPaths != null) {
        for (var path in attachmentPaths) {
          try {
            formData.files.add(MapEntry(
              'attachments[]',
              await MultipartFile.fromFile(path, filename: path.split('/').last),
            ));
          } catch (e) {
            // Skip invalid files
          }
        }
      }

      final cleanId = ticketId.replaceAll('-', '');
      final response = await _apiClient.dio.post(
        '/tickets/$cleanId/reply',
        data: formData,
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        await CacheService.remove(CacheService.ticketDetailKey(cleanId));
        return response.data['data'];
      } else {
        throw Exception('Gagal mengirim balasan');
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 422) {
        throw Exception(e.response!.data['message'] ?? 'Gagal mengirim balasan');
      }
      throw Exception('Gagal mengirim balasan: ${e.message}');
    }
  }

  /// Cancel a ticket.
  Future<void> cancelTicket(String ticketId) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final response = await _apiClient.dio.patch('/tickets/$cleanId/cancel');
      if (response.statusCode != 200) {
        throw Exception(response.data['message'] ?? 'Gagal membatalkan tiket');
      }
      await CacheService.removeByPrefix('ticket_');
    } on DioException catch (e) {
      if (e.response?.statusCode == 422) {
        throw Exception(e.response!.data['message'] ?? 'Gagal membatalkan tiket');
      }
      throw Exception('Gagal membatalkan tiket: ${e.message}');
    }
  }

  /// Accept ticket result.
  Future<void> acceptResult(String ticketId) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final response = await _apiClient.dio.post('/tickets/$cleanId/accept');
      if (response.statusCode != 200) {
        throw Exception(response.data['message'] ?? 'Gagal menerima hasil');
      }
      await CacheService.removeByPrefix('ticket_');
    } on DioException catch (e) {
      if (e.response?.statusCode == 422) {
        throw Exception(e.response!.data['message'] ?? 'Gagal menerima hasil');
      }
      throw Exception('Gagal menerima hasil: ${e.message}');
    }
  }

  /// Request revision on a ticket.
  Future<void> requestRevision(String ticketId, String reason, {List<String>? attachmentPaths}) async {
    try {
      final formData = FormData.fromMap({
        'catatan': reason,
      });

      if (attachmentPaths != null) {
        for (var path in attachmentPaths) {
          try {
            formData.files.add(MapEntry(
              'attachments[]',
              await MultipartFile.fromFile(path, filename: path.split('/').last),
            ));
          } catch (e) {
            // Skip invalid files
          }
        }
      }

      final cleanId = ticketId.replaceAll('-', '');
      final response = await _apiClient.dio.post(
        '/tickets/$cleanId/revision',
        data: formData,
      );

      if (response.statusCode != 200) {
        throw Exception(response.data['message'] ?? 'Gagal mengirim permintaan revisi');
      }
      await CacheService.removeByPrefix('ticket_');
    } on DioException catch (e) {
      if (e.response?.statusCode == 422) {
        throw Exception(e.response!.data['message'] ?? 'Gagal mengirim permintaan revisi');
      }
      throw Exception('Gagal mengirim permintaan revisi: ${e.message}');
    }
  }

  /// Get dashboard data (stats + recent tickets).
  Future<Map<String, dynamic>> getDashboard() async {
    try {
      final response = await _apiClient.dio.get('/dashboard');
      if (response.statusCode == 200) {
        return response.data['data'];
      } else {
        throw Exception('Gagal memuat dashboard');
      }
    } catch (e) {
      throw Exception('Gagal memuat dashboard: $e');
    }
  }

  Future<MultipartFile> _buildMultipartAttachment(XFile file) {
    return AttachmentService.createMultipartFile(file);
  }

  /// Get eligible loan recipients for handover (Admin).
  Future<Map<String, dynamic>> getLoanRecipients({
    int? ticketId,
    String? search,
  }) async {
    try {
      final response = await _apiClient.dio.get(
        '/tickets/loan-recipients',
        queryParameters: {
          if (ticketId != null) 'ticket_id': ticketId,
          if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        },
      );
      if (response.statusCode == 200) {
        final data = response.data['data'];
        return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
      }
      throw Exception(response.data['message'] ?? 'Gagal memuat daftar penerima alat');
    } on DioException catch (e) {
      throw Exception(e.response?.data['message'] ?? 'Gagal memuat daftar penerima alat');
    }
  }

  /// Handover borrowed asset/device (Admin).
  Future<TicketModel> serahkanAlat(
    String ticketId, {
    int? penerimaUserId,
    required String kondisi,
    String? catatan,
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final formData = FormData.fromMap({
        'kondisi_serah': TicketModel.normalizeKondisiKey(kondisi),
        if (penerimaUserId != null) 'penerima_alat_user_id': penerimaUserId,
        if (catatan != null && catatan.trim().isNotEmpty)
          'catatan_serah': catatan.trim(),
      });
      if (attachments != null && attachments.isNotEmpty) {
        for (final file in attachments.take(3)) {
          formData.files.add(MapEntry('lampiran[]', await _buildMultipartAttachment(file)));
        }
      }
      final response = await _apiClient.dio.post(
        '/tickets/$cleanId/serahkan-alat',
        data: formData,
        options: Options(
          sendTimeout: NetworkResilience.uploadSendTimeout,
          receiveTimeout: NetworkResilience.uploadReceiveTimeout,
        ),
      );
      if (response.statusCode != 200) {
        throw Exception(response.data['message'] ?? 'Gagal menandai serah-terima alat');
      }
      await CacheService.removeByPrefix('ticket_');
      return TicketModel.safeFromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
    } on DioException catch (e) {
      throw Exception(e.response?.data['message'] ?? 'Gagal menandai serah-terima alat');
    }
  }

  /// Report borrowed asset/device as returned by requester.
  Future<TicketModel> laporKembaliAlat(
    String ticketId, {
    String? catatan,
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final formData = FormData.fromMap({
        if (catatan != null && catatan.trim().isNotEmpty)
          'catatan_pengajuan_kembali': catatan.trim(),
      });
      if (attachments != null && attachments.isNotEmpty) {
        for (final file in attachments.take(3)) {
          formData.files.add(MapEntry('lampiran[]', await _buildMultipartAttachment(file)));
        }
      }
      final response = await _apiClient.dio.post(
        '/tickets/$cleanId/lapor-kembali-alat',
        data: formData,
        options: Options(
          sendTimeout: NetworkResilience.uploadSendTimeout,
          receiveTimeout: NetworkResilience.uploadReceiveTimeout,
        ),
      );
      if (response.statusCode != 200) {
        throw Exception(
          response.data['message'] ?? 'Gagal mengirim laporan pengembalian alat',
        );
      }
      await CacheService.removeByPrefix('ticket_');
      return TicketModel.safeFromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
    } on DioException catch (e) {
      throw Exception(
        e.response?.data['message'] ?? 'Gagal mengirim laporan pengembalian alat',
      );
    }
  }

  /// Return borrowed asset/device (Admin).
  Future<TicketModel> kembalikanAlat(
    String ticketId, {
    required String kondisi,
    String? catatan,
    List<XFile>? attachments,
  }) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final formData = FormData.fromMap({
        'kondisi_kembali': TicketModel.normalizeKondisiKey(kondisi),
        if (catatan != null && catatan.trim().isNotEmpty)
          'catatan_kembali': catatan.trim(),
      });
      if (attachments != null && attachments.isNotEmpty) {
        for (final file in attachments.take(3)) {
          formData.files.add(MapEntry('lampiran[]', await _buildMultipartAttachment(file)));
        }
      }
      final response = await _apiClient.dio.post(
        '/tickets/$cleanId/kembalikan-alat',
        data: formData,
        options: Options(
          sendTimeout: NetworkResilience.uploadSendTimeout,
          receiveTimeout: NetworkResilience.uploadReceiveTimeout,
        ),
      );
      if (response.statusCode != 200) {
        throw Exception(response.data['message'] ?? 'Gagal menandai pengembalian alat');
      }
      await CacheService.removeByPrefix('ticket_');
      return TicketModel.safeFromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
    } on DioException catch (e) {
      throw Exception(e.response?.data['message'] ?? 'Gagal menandai pengembalian alat');
    }
  }

  /// Finish an active room booking early.
  Future<TicketModel> finishBookingEarly(
    String ticketId, {
    String? catatan,
  }) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final response = await _apiClient.dio.post(
        '/tickets/$cleanId/finish-booking',
        data: {
          if (catatan != null && catatan.trim().isNotEmpty)
            'catatan': catatan.trim(),
        },
      );
      if (response.statusCode != 200) {
        throw Exception(
          response.data['message'] ?? 'Gagal menyelesaikan pemakaian ruangan',
        );
      }
      await CacheService.removeByPrefix('ticket_');
      return TicketModel.safeFromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
    } on DioException catch (e) {
      throw Exception(
        e.response?.data['message'] ?? 'Gagal menyelesaikan pemakaian ruangan',
      );
    }
  }

  /// Send info-only booking usage/cancellation confirmation for room or vehicle.
  Future<TicketModel> confirmBooking(
    String ticketId, {
    required String confirmationType,
    String? catatan,
  }) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final response = await _apiClient.dio.post(
        '/tickets/$cleanId/confirm-booking',
        data: {
          'confirmation_type': confirmationType,
          if (catatan != null && catatan.trim().isNotEmpty)
            'catatan': catatan.trim(),
        },
      );
      if (response.statusCode != 200) {
        throw Exception(
          response.data['message'] ?? 'Gagal mengirim informasi konfirmasi booking',
        );
      }
      await CacheService.removeByPrefix('ticket_');
      return TicketModel.safeFromJson(
        Map<String, dynamic>.from(response.data['data'] as Map),
      );
    } on DioException catch (e) {
      throw Exception(
        e.response?.data['message'] ?? 'Gagal mengirim informasi konfirmasi booking',
      );
    }
  }

  /// Update ticket priority (Admin).
  Future<void> updatePriority(String ticketId, String priority) async {
    try {
      final cleanId = ticketId.replaceAll('-', '');
      final response = await _apiClient.dio.patch(
        '/tickets/$cleanId/priority',
        data: {
          'priority': priority,
        },
      );
      if (response.statusCode != 200) {
        throw Exception(response.data['message'] ?? 'Gagal mengubah prioritas');
      }
    } on DioException catch (e) {
      throw Exception(e.response?.data['message'] ?? 'Gagal mengubah prioritas');
    }
  }
}
