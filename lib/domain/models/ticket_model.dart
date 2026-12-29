import 'dart:convert';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:halo_apu_mobile/core/utils/date_formatter.dart';

part 'ticket_model.freezed.dart';
part 'ticket_model.g.dart';

enum TicketStatus {
  @JsonValue('open') open,
  @JsonValue('on_proses') processing,
  @JsonValue('solve') solved,
  @JsonValue('reject') rejected,
  @JsonValue('dibatalkan') cancelled,
  @JsonValue('pending') pending,
  @JsonValue('need_revision') needRevision,
}

@freezed
sealed class TicketModel with _$TicketModel {
  const factory TicketModel({
    required String id,
    required String title,
    required String description,
    required String category,
    required TicketStatus status,
    required DateTime createdAt,
    required String requesterName,
    String? assignedTo,
    /// Asal pengajuan tiket: 'web' atau 'mobile'.
    @Default('web') String source,
    String? attachmentUrl,
    @JsonKey(includeToJson: false) List<TicketReply>? logs,
    List<Map<String, dynamic>>? operators,
    Map<String, dynamic>? csat,
  }) = _TicketModel;

  factory TicketModel.fromJson(Map<String, dynamic> json) => _$TicketModelFromJson(json);

  static TicketModel safeFromJson(Map<String, dynamic> json) {
    final map = Map<String, dynamic>.from(json);
    map['description'] ??= '';
    map['requesterName'] ??= 'Pengguna';
    map['category'] ??= 'Umum';
    final rawCreatedAt = map['createdAt'] ?? map['created_at'];
    map['createdAt'] = parseToLocal(rawCreatedAt).toIso8601String();
    const extraKeys = [
      'priority',
      'diserahkan_at',
      'diserahkan_oleh',
      'penerima_alat',
      'penerima_alat_user_id',
      'kondisi_serah',
      'catatan_serah',
      'pengembalian_diajukan_at',
      'catatan_pengajuan_kembali',
      'dikembalikan_at',
      'diterima_kembali_oleh',
      'kondisi_kembali',
      'catatan_kembali',
      'status_peminjaman',
      'alat_text',
      'rentang_waktu',
      'can_serahkan',
      'can_lapor_kembali',
      'can_kembalikan',
      'lampiran_serah',
      'lampiran_pengajuan_kembali',
      'lampiran_kembali',
      'wajib_kembali',
      'sla_response_time',
      'sla_resolution_time',
      'sla_response_deadline',
      'sla_resolution_deadline',
      'is_sla_breached',
      'is_breached',
      'is_sla_paused',
      'is_booking_past',
      'booking_end_time',
      'is_equipment_loan',
      'has_booking',
      'booking_id',
      'booking_nama_aset',
      'booking_tipe',
      'booking_status',
      'booking_status_label',
      'booking_waktu',
      'booking_start_iso',
      'booking_end_iso',
      'can_finish_booking_early',
      'booking_user_confirmation_status',
      'booking_user_confirmation_label',
      'booking_user_confirmation_note',
      'booking_user_confirmed_at',
      'booking_user_confirmed_by',
      'can_confirm_booking_use',
      'can_confirm_booking_cancel',
      'is_my_loan',
      'needs_my_return',
    ];

    final hasExtraKeys = extraKeys.any((k) => map.containsKey(k) && map[k] != null);
    if (hasExtraKeys || map['description'] is Map) {
      Map<String, dynamic> descMap = {};
      if (map['description'] is Map) {
        descMap = Map<String, dynamic>.from(map['description'] as Map);
      } else if (map['description'] is String && (map['description'] as String).trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(map['description'] as String);
          if (decoded is Map) {
            descMap = Map<String, dynamic>.from(decoded);
          } else {
            descMap['deskripsi'] = map['description'];
          }
        } catch (_) {
          descMap['deskripsi'] = map['description'];
        }
      }
      for (final k in extraKeys) {
        if (map.containsKey(k) && map[k] != null) {
          descMap[k] = map[k];
        }
      }
      map['description'] = jsonEncode(descMap);
    }
    final rawStatus = map['status']?.toString().toLowerCase() ?? 'open';
    switch (rawStatus) {
      case 'on_proses':
      case 'processing':
      case 'assigned':
        map['status'] = 'on_proses';
        break;
      case 'solve':
      case 'solved':
      case 'selesai':
        map['status'] = 'solve';
        break;
      case 'reject':
      case 'rejected':
        map['status'] = 'reject';
        break;
      case 'dibatalkan':
      case 'cancelled':
        map['status'] = 'dibatalkan';
        break;
      case 'need_revision':
        map['status'] = 'need_revision';
        break;
      case 'pending':
        map['status'] = 'pending';
        break;
      default:
        map['status'] = 'open';
    }
    if (map['operators'] is List) {
      map['operators'] = (map['operators'] as List)
          .map((e) => e is Map ? Map<String, dynamic>.from(e) : null)
          .whereType<Map<String, dynamic>>()
          .toList();
    }
    if (map['logs'] is List) {
      map['logs'] = (map['logs'] as List)
          .map((e) => e is Map ? Map<String, dynamic>.from(e) : null)
          .whereType<Map<String, dynamic>>()
          .map((e) {
            if (e['attachments'] is List) {
              e['attachments'] = (e['attachments'] as List)
                  .map((a) => a is Map ? Map<String, dynamic>.from(a) : null)
                  .whereType<Map<String, dynamic>>()
                  .toList();
            }
            return e;
          })
          .toList();
    }
    return TicketModel.fromJson(map);
  }

  /// Menormalisasi nilai kondisi alat ke nilai kanonis backend:
  /// `'baik'`, `'tidak_lengkap'`, atau `'rusak'`.
  static String normalizeKondisiKey(String? raw) {
    final normalized = (raw ?? '')
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
    if (normalized == 'rusak') return 'rusak';
    if (normalized == 'tidak_lengkap' || normalized == 'kurang_lengkap') {
      return 'tidak_lengkap';
    }
    return 'baik';
  }

  /// Mengubah nilai kondisi alat menjadi label ramah pengguna.
  static String formatKondisiLabel(String? raw) {
    switch (normalizeKondisiKey(raw)) {
      case 'rusak':
        return 'Rusak';
      case 'tidak_lengkap':
        return 'Kurang Lengkap';
      default:
        return 'Bagus (Baik)';
    }
  }
}

@freezed
sealed class TicketReply with _$TicketReply {
  const factory TicketReply({
    required int id,
    required String action,
    required String note,
    required DateTime createdAt,
    int? adminId,
    String? adminName,
    required bool isFromAdmin,
    @Default(false) bool isEdited,
    DateTime? editedAt,
    List<Map<String, dynamic>>? attachments,
  }) = _TicketReply;

  /// Urutkan riwayat/chat secara kronologis (terlama di atas, terbaru di bawah seperti WhatsApp).
  static List<TicketReply> sortChronologically(List<TicketReply> replies) {
    final sorted = List<TicketReply>.from(replies);
    sorted.sort((a, b) {
      final byTime = a.createdAt.toUtc().compareTo(b.createdAt.toUtc());
      if (byTime != 0) return byTime;
      return a.id.compareTo(b.id);
    });
    return sorted;
  }

  factory TicketReply.fromJson(Map<String, dynamic> json) {
    final map = Map<String, dynamic>.from(json);
    map['id'] = map['id'] is int ? map['id'] : (int.tryParse(map['id']?.toString() ?? '0') ?? 0);
    map['action'] = (map['action'] ?? map['aksi'] ?? '').toString();
    map['note'] = (map['note'] ?? map['catatan'] ?? '').toString();
    final rawCreatedAt = map['createdAt'] ?? map['created_at'] ?? map['timestamp'];
    map['createdAt'] = parseToLocal(rawCreatedAt).toIso8601String();

    final rawAdminId = map['adminId'] ?? map['admin_id'];
    final int? parsedAdminId = rawAdminId is int
        ? rawAdminId
        : int.tryParse(rawAdminId?.toString() ?? '');
    map['adminId'] = parsedAdminId;

    final rawAdminName = map['adminName'] ??
        map['admin_name'] ??
        (map['admin'] is Map
            ? (map['admin']['name'] ?? map['admin']['username'])
            : null);
    map['adminName'] = rawAdminName?.toString();

    final rawIsFromAdmin = map['isFromAdmin'] ?? map['is_from_admin'];
    map['isFromAdmin'] = rawIsFromAdmin == true ||
        rawIsFromAdmin == 1 ||
        rawIsFromAdmin?.toString() == '1' ||
        parsedAdminId != null;

    final rawIsEdited = map['is_edited'] ?? map['isEdited'];
    map['isEdited'] = rawIsEdited == true ||
        rawIsEdited == 1 ||
        rawIsEdited?.toString() == '1';

    final parsedEditedAt =
        _tryParseOptionalLocalDate(map['edited_at'] ?? map['editedAt']);
    map['editedAt'] = parsedEditedAt?.toIso8601String();

    if (map['attachments'] is List) {
      map['attachments'] = (map['attachments'] as List)
          .map((a) => a is Map ? Map<String, dynamic>.from(a) : null)
          .whereType<Map<String, dynamic>>()
          .toList();
    }
    return _$TicketReplyFromJson(map);
  }
}

DateTime? _tryParseOptionalLocalDate(dynamic val) {
  if (val == null) return null;
  if (val is DateTime) return val.toLocal();
  final s = val.toString().trim();
  if (s.isEmpty || s == 'null') return null;
  final hasTime = s.contains('T') || s.contains(' ');
  final hasZ = s.contains('Z') || s.contains('z');
  final hasOffset = hasTime && RegExp(r'[+-]\d{2}(?::?\d{2})?$').hasMatch(s);
  final normalized = (!hasZ && !hasOffset && hasTime)
      ? '${s.replaceFirst(' ', 'T')}Z'
      : s;
  return DateTime.tryParse(normalized)?.toLocal();
}

// TicketReply punya fromJson kustom, jadi generator tidak membuat helper-nya.
TicketReply _$TicketReplyFromJson(Map<String, dynamic> json) => TicketReply(
      id: json['id'] as int,
      action: json['action'] as String,
      note: json['note'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      adminId: json['adminId'] as int?,
      adminName: json['adminName'] as String?,
      isFromAdmin: json['isFromAdmin'] as bool,
      isEdited: json['isEdited'] as bool? ?? false,
      editedAt: json['editedAt'] != null
          ? DateTime.parse(json['editedAt'] as String)
          : null,
      attachments: (json['attachments'] as List<dynamic>?)
          ?.map((e) => e as Map<String, dynamic>)
          .toList(),
    );

extension TicketModelX on TicketModel {
  String? get priority => parsedFormData?['priority']?.toString();
  bool get isPengembalianAlat => isEquipmentLoan;
  bool get isKendaraan {
    final cat = category.toLowerCase();
    final tit = title.toLowerCase();
    if (cat.contains('kendaraan') ||
        cat.contains('mobil') ||
        tit.contains('kendaraan') ||
        tit.contains('mobil')) {
      return true;
    }
    final form = parsedFormData;
    if (form != null) {
      for (final key in form.keys) {
        final k = key.toLowerCase();
        if (k.contains('kendaraan') ||
            k.contains('mobil') ||
            k.contains('plat') ||
            k.contains('driver')) {
          return true;
        }
      }
    }
    return false;
  }

  bool get isSchedulePast {
    if (parsedFormData?['is_booking_past'] == true) return true;

    final rawEnd = parsedFormData?['booking_end_time'] ??
        parsedFormData?['tanggal_selesai'] ??
        parsedFormData?['end_time'];
    if (rawEnd != null) {
      final parsed = DateTime.tryParse(rawEnd.toString());
      if (parsed != null) {
        return DateTime.now().isAfter(parsed);
      }
    }

    final form = parsedFormData;
    if (form != null && form.isNotEmpty) {
      String? dateStr;
      String? timeStr;

      for (final entry in form.entries) {
        final key = entry.key.toLowerCase();
        final val = entry.value?.toString().trim();
        if (val == null || val.isEmpty) continue;

        if (dateStr == null && (key.contains('tanggal') || key.contains('tgl'))) {
          if (RegExp(r'\d{4}[-/]\d{1,2}[-/]\d{1,2}').hasMatch(val) ||
              RegExp(r'\d{1,2}[-/]\d{1,2}[-/]\d{4}').hasMatch(val)) {
            dateStr = val;
          }
        }

        if (timeStr == null &&
            (key.contains('kembali') ||
                key.contains('selesai') ||
                key.contains('sampai') ||
                key.contains('pengembalian'))) {
          if (RegExp(r'^\d{1,2}:\d{2}(:\d{2})?$').hasMatch(val)) {
            timeStr = val;
          }
        }
      }

      if (dateStr != null) {
        try {
          DateTime? date;
          if (dateStr.contains('-')) {
            final parts = dateStr.split('-');
            if (parts[0].length == 4) {
              date = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
            } else {
              date = DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
            }
          } else if (dateStr.contains('/')) {
            final parts = dateStr.split('/');
            if (parts[0].length == 4) {
              date = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
            } else {
              date = DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
            }
          }

          if (date != null) {
            int hour = 23;
            int minute = 59;
            if (timeStr != null) {
              final tParts = timeStr.split(':');
              hour = int.parse(tParts[0]);
              minute = int.parse(tParts[1]);
            }
            final endDateTime = DateTime(date.year, date.month, date.day, hour, minute);
            return DateTime.now().isAfter(endDateTime);
          }
        } catch (_) {}
      }
    }

    return false;
  }

  static String? _nonEmptyString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  static List<Map<String, dynamic>> _parseAttachmentList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  bool get isSudahDiserahkan => parsedFormData?['diserahkan_at'] != null;
  String? get diserahkanAtFormatted => _nonEmptyString(parsedFormData?['diserahkan_at']);
  String? get diserahkanOleh => _nonEmptyString(parsedFormData?['diserahkan_oleh']);
  String? get penerimaAlat => _nonEmptyString(parsedFormData?['penerima_alat']);
  int? get penerimaAlatUserId {
    final val = parsedFormData?['penerima_alat_user_id'];
    if (val is int) return val;
    return int.tryParse(val?.toString() ?? '');
  }
  String? get kondisiSerah => _nonEmptyString(parsedFormData?['kondisi_serah']);
  String? get catatanSerah => _nonEmptyString(parsedFormData?['catatan_serah']);
  bool get isPengembalianDiajukan =>
      parsedFormData?['pengembalian_diajukan_at'] != null;
  String? get pengembalianDiajukanAtFormatted =>
      _nonEmptyString(parsedFormData?['pengembalian_diajukan_at']);
  String? get catatanPengajuanKembali =>
      _nonEmptyString(parsedFormData?['catatan_pengajuan_kembali']);
  bool get isSudahDikembalikan => parsedFormData?['dikembalikan_at'] != null;
  String? get dikembalikanAtFormatted => _nonEmptyString(parsedFormData?['dikembalikan_at']);
  String? get diterimaKembaliOleh => _nonEmptyString(parsedFormData?['diterima_kembali_oleh']);
  String? get kondisiKembali => _nonEmptyString(parsedFormData?['kondisi_kembali']);
  String? get catatanKembali => _nonEmptyString(parsedFormData?['catatan_kembali']);
  String? get statusPeminjaman => _nonEmptyString(parsedFormData?['status_peminjaman']);
  String? get alatText => _nonEmptyString(parsedFormData?['alat_text']);
  String? get rentangWaktu => _nonEmptyString(parsedFormData?['rentang_waktu']);
  bool get canSerahkan => parsedFormData?['can_serahkan'] == true;
  bool get canLaporKembali => parsedFormData?['can_lapor_kembali'] == true;
  bool get canKembalikan => parsedFormData?['can_kembalikan'] == true;
  bool get isEquipmentLoan {
    // Gunakan flag eksplisit backend jika tersedia agar layanan booking
    // (mis. "Peminjaman Ruangan") tidak salah dikira peminjaman alat.
    final explicitLoan = parsedFormData?['is_equipment_loan'];
    if (explicitLoan is bool) return explicitLoan;

    if ((bookingTipe ?? '').toLowerCase().contains('ruang')) {
      return false;
    }

    final hasLoanSignal = parsedFormData?['wajib_kembali'] == true ||
        parsedFormData?['status_peminjaman'] != null ||
        parsedFormData?['diserahkan_at'] != null ||
        parsedFormData?['dikembalikan_at'] != null;
    if (hasLoanSignal) return true;

    if (hasBooking) return false;

    final cat = category.toLowerCase();
    final tit = title.toLowerCase();
    return cat.contains('peminjaman alat') ||
        tit.contains('peminjaman alat') ||
        cat.contains('alat');
  }
  bool get hasBooking =>
      parsedFormData?['has_booking'] == true || bookingId != null;
  int? get bookingId {
    final val = parsedFormData?['booking_id'];
    if (val is int) return val;
    return int.tryParse(val?.toString() ?? '');
  }
  String? get bookingNamaAset =>
      _nonEmptyString(parsedFormData?['booking_nama_aset']);
  String? get bookingTipe => _nonEmptyString(parsedFormData?['booking_tipe']);
  String? get bookingStatus =>
      _nonEmptyString(parsedFormData?['booking_status']);
  String? get bookingStatusLabel =>
      _nonEmptyString(parsedFormData?['booking_status_label']);
  String? get bookingWaktu =>
      _nonEmptyString(parsedFormData?['booking_waktu']);
  bool get canFinishBookingEarly =>
      parsedFormData?['can_finish_booking_early'] == true;
  String? get bookingUserConfirmationStatus =>
      _nonEmptyString(parsedFormData?['booking_user_confirmation_status']);
  String? get bookingUserConfirmationLabel =>
      _nonEmptyString(parsedFormData?['booking_user_confirmation_label']);
  String? get bookingUserConfirmationNote =>
      _nonEmptyString(parsedFormData?['booking_user_confirmation_note']);
  String? get bookingUserConfirmedAt =>
      _nonEmptyString(parsedFormData?['booking_user_confirmed_at']);
  String? get bookingUserConfirmedBy =>
      _nonEmptyString(parsedFormData?['booking_user_confirmed_by']);
  bool get canConfirmBookingUse =>
      parsedFormData?['can_confirm_booking_use'] == true;
  bool get canConfirmBookingCancel =>
      parsedFormData?['can_confirm_booking_cancel'] == true;
  bool get isMyLoan => parsedFormData?['is_my_loan'] == true;
  bool get needsMyReturn => parsedFormData?['needs_my_return'] == true;
  List<Map<String, dynamic>> get lampiranSerah =>
      _parseAttachmentList(parsedFormData?['lampiran_serah']);
  List<Map<String, dynamic>> get lampiranPengajuanKembali =>
      _parseAttachmentList(parsedFormData?['lampiran_pengajuan_kembali']);
  List<Map<String, dynamic>> get lampiranKembali =>
      _parseAttachmentList(parsedFormData?['lampiran_kembali']);
  String? get slaResponseTime =>
      parsedFormData?['sla_response_time']?.toString() ??
      parsedFormData?['sla_response_deadline']?.toString();
  String? get slaResolutionTime =>
      parsedFormData?['sla_resolution_time']?.toString() ??
      parsedFormData?['sla_resolution_deadline']?.toString();
  bool get isSlaBreached =>
      parsedFormData?['is_sla_breached'] == true ||
      parsedFormData?['is_breached'] == true;
  bool get isSlaPaused =>
      parsedFormData?['is_sla_paused'] == true || status == TicketStatus.pending;
  String get statusIndonesianLabel {
    switch (status) {
      case TicketStatus.open:
        return 'Menunggu';
      case TicketStatus.processing:
        return 'Diproses';
      case TicketStatus.solved:
        return 'Selesai';
      case TicketStatus.rejected:
        return 'Ditolak';
      case TicketStatus.needRevision:
        return 'Perlu Revisi';
      case TicketStatus.cancelled:
        return 'Dibatalkan';
      case TicketStatus.pending:
        return 'Tertunda';
    }
  }

  Map<String, dynamic>? get parsedFormData {
    if (description.isEmpty) return null;
    try {
      final decoded = jsonDecode(description);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Format ringkasan form data cerdas untuk kartu tiket
  List<MapEntry<String, String>> get summaryItems {
    final map = parsedFormData;
    if (map == null || map.isEmpty) return [];

    final List<MapEntry<String, String>> items = [];

    const internalKeys = {
      'priority',
      'diserahkan_at',
      'diserahkan_oleh',
      'penerima_alat',
      'penerima_alat_user_id',
      'kondisi_serah',
      'catatan_serah',
      'pengembalian_diajukan_at',
      'catatan_pengajuan_kembali',
      'dikembalikan_at',
      'diterima_kembali_oleh',
      'kondisi_kembali',
      'catatan_kembali',
      'status_peminjaman',
      'alat_text',
      'rentang_waktu',
      'can_serahkan',
      'can_lapor_kembali',
      'can_kembalikan',
      'lampiran_serah',
      'lampiran_pengajuan_kembali',
      'lampiran_kembali',
      'wajib_kembali',
      'sla_response_time',
      'sla_resolution_time',
      'sla_response_deadline',
      'sla_resolution_deadline',
      'is_sla_breached',
      'is_breached',
      'is_sla_paused',
      'is_booking_past',
      'booking_end_time',
      'is_equipment_loan',
      'has_booking',
      'booking_id',
      'booking_nama_aset',
      'booking_tipe',
      'booking_status',
      'booking_status_label',
      'booking_waktu',
      'booking_start_iso',
      'booking_end_iso',
      'can_finish_booking_early',
      'can_confirm_booking_use',
      'can_confirm_booking_cancel',
      'is_my_loan',
      'needs_my_return',
      'deskripsi',
    };

    map.forEach((rawKey, value) {
      final lowerKey = rawKey.trim().toLowerCase();
      if (internalKeys.contains(lowerKey) ||
          lowerKey.startsWith('is_') ||
          lowerKey.startsWith('sla_') ||
          lowerKey.startsWith('booking_') ||
          lowerKey.contains('deadline') ||
          lowerKey.contains('breached') ||
          lowerKey == 'booking_end_time') {
        return;
      }
      if (value == null) return;
      final valStr = value.toString().trim();
      if (valStr.isEmpty) return;

      // Jangan ulangi field jika nilainya persis sama dengan judul tiket
      if (valStr.toLowerCase() == title.toLowerCase()) return;

      // Jika key murni angka (field ID database seperti '57', '58'), kosongkan agar tidak muncul angka aneh
      String cleanKey = '';
      if (int.tryParse(rawKey.trim()) == null) {
        cleanKey = rawKey
            .replaceAll('_', ' ')
            .split(' ')
            .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
            .join(' ');
      }

      items.add(MapEntry(cleanKey, valStr));
    });

    return items;
  }

  String get formattedDescription {
    if (description.isEmpty) return '-';
    final items = summaryItems;
    if (items.isNotEmpty) {
      return items.map((e) => e.key.isNotEmpty ? '${e.key}: ${e.value}' : e.value).join(' • ');
    }
    return description;
  }
}
