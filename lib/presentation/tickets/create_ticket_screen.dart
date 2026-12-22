import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:halo_apu_mobile/presentation/widgets/animated_success_check.dart';
import 'package:image_picker/image_picker.dart';
import 'package:halo_apu_mobile/core/services/attachment_service.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/core/utils/booking_schedule_validator.dart';
import 'package:halo_apu_mobile/core/utils/dynamic_form_helper.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';
import 'package:halo_apu_mobile/presentation/widgets/offline_banner.dart';
import 'package:halo_apu_mobile/presentation/widgets/image_doodle_screen.dart';
import 'providers/user_ticket_provider.dart';
import 'providers/admin_ticket_provider.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/monitor_provider.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/data/repositories/dashboard_repository.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'widgets/asset_booking_schedule_widget.dart';

class CreateTicketScreen extends ConsumerStatefulWidget {
  final PendingTicketItem? initialPendingTicket;
  final TicketService? ticketService;
  final String? initialLocationNote;

  const CreateTicketScreen({
    super.key,
    this.initialPendingTicket,
    this.ticketService,
    this.initialLocationNote,
  });

  @override
  ConsumerState<CreateTicketScreen> createState() => _CreateTicketScreenState();
}

class _CreateTicketScreenState extends ConsumerState<CreateTicketScreen> {
  static final Random _idRand = Random();
  final PageController _pageController = PageController();
  late final TicketService _ticketService = widget.ticketService ?? TicketService();
  int _currentStep = 0;
  final int _totalSteps = 4;

  // Step 1: Service selection
  List<Map<String, dynamic>> _units = [];
  bool _isLoadingUnits = true;
  int? _selectedUnitIndex;
  int? _selectedSubUnitIndex;

  // Step 2 & 3: Dynamic form
  List<Map<String, dynamic>> _formFields = [];
  List<Map<String, dynamic>> _uploadFields = [];
  final Map<String, dynamic> _formData = {};
  final Map<String, List<XFile>> _attachmentFiles = {};
  bool _isLoadingFields = false;
  bool _isFieldsSchemaLoaded = false;
  bool _fieldsLoadFailedOffline = false;
  int? _loadedSubUnitId;

  bool _hasScheduleConflict = false;
  String? _scheduleConflictMessage;

  // Submission state
  bool _isSubmitting = false;
  String? _submissionQueueId;
  Timer? _draftDebounce;

  bool get _isEditingQueue => widget.initialPendingTicket != null;

  int? get _selectedSubUnitId {
    if (_selectedUnitIndex == null || _selectedSubUnitIndex == null) return null;
    if (_selectedUnitIndex! < 0 || _selectedUnitIndex! >= _units.length) return null;
    final subUnits = _units[_selectedUnitIndex!]['sub_units'];
    if (subUnits is! List ||
        _selectedSubUnitIndex! < 0 ||
        _selectedSubUnitIndex! >= subUnits.length) {
      return null;
    }
    final rawId = subUnits[_selectedSubUnitIndex!]['id'];
    return rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
  }

  bool get _isSelectedFormReady =>
      _selectedSubUnitId != null &&
      _loadedSubUnitId == _selectedSubUnitId &&
      _isFieldsSchemaLoaded &&
      !_isLoadingFields &&
      !_fieldsLoadFailedOffline;

  final List<String> _stepTitles = [
    'Pilih Layanan',
    'Isi Detail',
    'Lampiran',
    'Ulasan & Kirim'
  ];

  @override
  void initState() {
    super.initState();
    _submissionQueueId = widget.initialPendingTicket?.queueId;
    _loadDraftAndServices();
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadDraftAndServices() async {
    await _loadServices();
    if (!mounted) return;
    final pendingItem = widget.initialPendingTicket;
    if (pendingItem != null) {
      _hydrateFromPendingTicket(pendingItem);
    } else {
      _loadDraft();
    }
  }

  void _hydrateFromPendingTicket(PendingTicketItem item) {
    int? foundUnitIndex;
    int? foundSubUnitIndex;
    for (var uIdx = 0; uIdx < _units.length; uIdx++) {
      final subUnits = _units[uIdx]['sub_units'] as List? ?? const [];
      for (var sIdx = 0; sIdx < subUnits.length; sIdx++) {
        final rawId = subUnits[sIdx]['id'];
        final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
        if (id == item.subUnitId) {
          foundUnitIndex = uIdx;
          foundSubUnitIndex = sIdx;
          break;
        }
      }
      if (foundUnitIndex != null) break;
    }

    setState(() {
      _selectedUnitIndex = foundUnitIndex;
      _selectedSubUnitIndex = foundSubUnitIndex;
      _formData
        ..clear()
        ..addAll(item.formData);
      _attachmentFiles.clear();
      for (final entry in item.attachments) {
        if (!kIsWeb &&
            entry.storedPath.isNotEmpty &&
            !File(entry.storedPath).existsSync()) {
          continue;
        }
        _attachmentFiles
            .putIfAbsent(entry.fieldKey, () => <XFile>[])
            .add(
              XFile(
                entry.storedPath,
                name: entry.originalName,
                mimeType: entry.mimeType,
              ),
            );
      }
    });

    if (foundUnitIndex != null && foundSubUnitIndex != null) {
      _loadFormFields(item.subUnitId, preserveFormData: true);
    }
  }

  void _loadDraft() {
    if (!Hive.isBoxOpen('ticket_drafts')) return;
    final box = Hive.box('ticket_drafts');
    if (box.isNotEmpty) {
      final rawUnitIdx = box.get('selectedUnitIndex');
      final rawSubIdx = box.get('selectedSubUnitIndex');
      final parsedUnitIdx =
          rawUnitIdx is int ? rawUnitIdx : int.tryParse(rawUnitIdx?.toString() ?? '');
      final parsedSubIdx =
          rawSubIdx is int ? rawSubIdx : int.tryParse(rawSubIdx?.toString() ?? '');
      final validUnitIdx =
          parsedUnitIdx != null && parsedUnitIdx >= 0 && parsedUnitIdx < _units.length
              ? parsedUnitIdx
              : null;
      final subUnitsList = validUnitIdx != null
          ? (_units[validUnitIdx]['sub_units'] as List? ?? const [])
          : const [];
      final validSubIdx =
          parsedSubIdx != null && parsedSubIdx >= 0 && parsedSubIdx < subUnitsList.length
              ? parsedSubIdx
              : null;

      setState(() {
        _selectedUnitIndex = validUnitIdx;
        _selectedSubUnitIndex = validSubIdx;

        final draftForm = box.get('formData');
        if (draftForm != null) {
          final Map<String, dynamic> mapped = Map<String, dynamic>.from(draftForm);
          _formData.addAll(mapped);
        }

        final draftFiles = box.get('attachmentFiles');
        if (draftFiles != null) {
          final Map<String, dynamic> mappedFiles = Map<String, dynamic>.from(draftFiles);
          mappedFiles.forEach((key, paths) {
            final validFiles = (paths as List)
                .map((p) => p.toString())
                .where((p) => kIsWeb || (p.isNotEmpty && File(p).existsSync()))
                .map((p) => XFile(p))
                .toList();
            if (validFiles.isNotEmpty) {
              _attachmentFiles[key] = validFiles;
            }
          });
        }
      });

      if (validUnitIdx != null && validSubIdx != null) {
        final rawSubId = subUnitsList[validSubIdx]['id'];
        final subUnitId = rawSubId is int ? rawSubId : int.tryParse(rawSubId?.toString() ?? '');
        if (subUnitId != null && subUnitId > 0) {
          _loadFormFields(subUnitId, preserveFormData: true);
        }
      }
    }
  }

  void _saveDraft() {
    if (_isEditingQueue) return;
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || !Hive.isBoxOpen('ticket_drafts')) return;
      try {
        final box = Hive.box('ticket_drafts');
        box.put('selectedUnitIndex', _selectedUnitIndex);
        box.put('selectedSubUnitIndex', _selectedSubUnitIndex);
        box.put('formData', _formData);

        // Save file paths
        final Map<String, List<String>> filePaths = {};
        _attachmentFiles.forEach((key, files) {
          filePaths[key] = files.map((f) => f.path).toList();
        });
        box.put('attachmentFiles', filePaths);
      } catch (_) {}
    });
  }

  List<Map<String, dynamic>> _mapUnitsPayload(List<dynamic> data) {
    return data.map<Map<String, dynamic>>((u) => {
      'id': u['id'],
      'nama': u['nama'] ?? u['nama_unit'] ?? 'Unit',
      'deskripsi': u['deskripsi'] ?? '',
      'sub_units': (u['sub_units'] as List<dynamic>?)?.map<Map<String, dynamic>>((s) {
        final Map<String, dynamic> sMap = Map<String, dynamic>.from(s as Map);
        return {
          ...sMap,
          'id': s['id'],
          'nama_layanan': s['nama_layanan'] ?? 'Layanan',
          'deskripsi': s['deskripsi'] ?? '',
          'is_monitored': s['is_monitored'] == true || s['is_monitored'] == 1 || s['is_monitored'] == '1',
          'monitor_kategori': s['monitor_kategori']?.toString(),
          'monitor_asset_field_id': s['monitor_asset_field_id']?.toString(),
          'monitor_date_field_id': s['monitor_date_field_id']?.toString(),
          'monitor_end_date_field_id': s['monitor_end_date_field_id']?.toString(),
          'monitor_start_field_id': s['monitor_start_field_id']?.toString(),
          'monitor_end_field_id': s['monitor_end_field_id']?.toString(),
        };
      }).toList() ?? [],
    }).toList();
  }

  void _applyRawFormFields(List<dynamic> data) {
    final List<Map<String, dynamic>> rawFormFields = [];
    final List<Map<String, dynamic>> uploads = [];
    for (var field in data) {
      final Map<String, dynamic> mapped = {
        'id': field['id'].toString(),
        'label': field['label'] ?? '',
        'type': field['tipe_field'] ?? 'teks_pendek',
        'required': field['wajib'] == true || field['wajib'] == 1,
        'options': field['opsi'] is List
            ? (field['opsi'] as List).map((e) => e.toString()).toList()
            : <String>[],
        'parent_field_id': field['parent_field_id']?.toString(),
        'trigger_value': field['trigger_value'],
      };

      if (mapped['type'] == 'upload_gambar' || mapped['type'] == 'upload_file') {
        uploads.add(mapped);
      } else {
        rawFormFields.add(mapped);
      }
    }
    _uploadFields = uploads;
    _formFields = DynamicFormHelper.orderFieldsTree(rawFormFields);

    final locationNote = widget.initialLocationNote?.trim() ?? '';
    if (locationNote.isNotEmpty) {
      for (final field in _formFields) {
        final type = (field['type'] ?? '').toString().toLowerCase();
        if (type != 'text' && type != 'textarea') continue;
        final key = (field['name'] ?? field['key'] ?? field['id'] ?? '').toString();
        if (key.isEmpty) continue;
        final existing = (_formData[key] ?? '').toString().trim();
        if (existing.isNotEmpty) continue;
        final haystack =
            '${field['label'] ?? ''} ${field['name'] ?? ''}'.toLowerCase();
        if (haystack.contains('lokasi') ||
            haystack.contains('ruangan') ||
            haystack.contains('tempat') ||
            haystack.contains('area')) {
          _formData[key] = locationNote;
          break;
        }
      }
    }
  }

  Future<void> _loadServices({bool forceRefresh = false}) async {
    final cached = CacheService.getWithMeta(CacheService.servicesKey());
    if (cached != null && cached.data is List && mounted) {
      setState(() {
        _units = _mapUnitsPayload(cached.data as List<dynamic>);
        _isLoadingUnits = false;
      });
    }

    if (cached != null && cached.isFresh && !forceRefresh) {
      return;
    }

    final result = await _ticketService.getServices(forceRefresh: forceRefresh);
    if (mounted) {
      setState(() {
        _isLoadingUnits = false;
        if (result['success'] == true && result['data'] is List) {
          _units = _mapUnitsPayload(result['data'] as List<dynamic>);
        }
      });
    }
  }

  List<dynamic>? _findEmbeddedFieldsInLoadedUnits(int subUnitId) {
    for (final unit in _units) {
      final subUnits = unit['sub_units'];
      if (subUnits is! List) continue;
      for (final subUnit in subUnits) {
        if (subUnit is! Map) continue;
        final id = subUnit['id'] is int
            ? subUnit['id'] as int
            : int.tryParse(subUnit['id']?.toString() ?? '');
        if (id == subUnitId && subUnit['form_fields'] is List) {
          return subUnit['form_fields'] as List<dynamic>;
        }
      }
    }
    return TicketService.findEmbeddedFormFields(subUnitId);
  }

  Future<void> _loadFormFields(
    int subUnitId, {
    bool preserveFormData = false,
    bool forceRefresh = false,
  }) async {
    final cached = CacheService.getWithMeta(CacheService.formFieldsKey(subUnitId));
    final cachedFields = cached != null && cached.data is List
        ? cached.data as List<dynamic>
        : null;
    final embeddedFields =
        cachedFields == null ? _findEmbeddedFieldsInLoadedUnits(subUnitId) : null;
    final initialFields = cachedFields ?? embeddedFields;

    setState(() {
      _loadedSubUnitId = subUnitId;
      _fieldsLoadFailedOffline = false;
      if (!preserveFormData) {
        _formFields = [];
        _uploadFields = [];
        _formData.clear();
        _attachmentFiles.clear();
        _hasScheduleConflict = false;
        _scheduleConflictMessage = null;
      }
      if (initialFields != null) {
        _applyRawFormFields(initialFields);
        _isFieldsSchemaLoaded = true;
        _isLoadingFields = false;
      } else {
        _isFieldsSchemaLoaded = false;
        _isLoadingFields = true;
      }
    });

    if (embeddedFields != null) {
      unawaited(
        CacheService.put(
          CacheService.formFieldsKey(subUnitId),
          embeddedFields,
          ttlSeconds: 3600,
          maxRetentionSeconds: CacheService.catalogMaxRetentionSeconds,
        ),
      );
    }

    if (cached != null && cached.isFresh && !forceRefresh) {
      return;
    }

    final result = await _ticketService.getFormFields(
      subUnitId,
      forceRefresh: forceRefresh,
    );
    if (mounted) {
      if (_loadedSubUnitId != subUnitId) return;
      setState(() {
        _isLoadingFields = false;
        if (result['success'] == true && result['data'] is List) {
          _isFieldsSchemaLoaded = true;
          _fieldsLoadFailedOffline = false;
          _applyRawFormFields(result['data'] as List<dynamic>);
        } else if (initialFields == null) {
          _isFieldsSchemaLoaded = false;
          _fieldsLoadFailedOffline =
              result['isNetworkError'] == true || !NetworkStatus.isOnline;
        }
      });
    }
  }

  bool _isFieldVisible(Map<String, dynamic> field) {
    return DynamicFormHelper.isFieldVisible(
      field,
      _formData,
      [..._formFields, ..._uploadFields],
    );
  }

  bool _isValueMissing(Map<String, dynamic> field, dynamic val) {
    final type = field['type']?.toString() ?? '';
    if (type == 'checkbox') {
      return val != true;
    }
    if (val == null) return true;
    if (val is List) return val.isEmpty;
    if (val is String) return val.trim().isEmpty;
    return val.toString().trim().isEmpty;
  }

  bool _validateStep2Fields() {
    if (_isLoadingFields || !_isSelectedFormReady) {
      _showError(
        'Formulir layanan belum dimuat. Hubungkan ke internet lalu muat ulang form terlebih dahulu.',
      );
      return false;
    }

    for (final field in _formFields) {
      if (field['type'] == 'info_peraturan') continue;
      if (field['required'] == true && _isFieldVisible(field)) {
        final val = _formData[field['id']];
        if (_isValueMissing(field, val)) {
          _showError('${field['label']} wajib diisi!');
          return false;
        }
      }
    }

    final currentSubUnit =
        (_selectedUnitIndex != null && _selectedSubUnitIndex != null)
            ? _units[_selectedUnitIndex!]['sub_units'][_selectedSubUnitIndex!]
            : null;
    final rangeError = BookingScheduleValidator.validateScheduleRange(
      subUnit: currentSubUnit,
      formFields: _formFields,
      formData: _formData,
    );
    if (rangeError != null) {
      _showError(rangeError);
      return false;
    }

    if (_hasScheduleConflict) {
      _showError(
        _scheduleConflictMessage ??
            'Jadwal bentrok dengan reservasi yang sudah ada!',
      );
      return false;
    }

    return true;
  }

  bool _validateStep3Uploads() {
    if (_isLoadingFields || !_isSelectedFormReady) {
      _showError(
        'Formulir layanan belum dimuat. Hubungkan ke internet lalu muat ulang form terlebih dahulu.',
      );
      return false;
    }

    for (final field in _uploadFields) {
      if (field['required'] == true && _isFieldVisible(field)) {
        final files = _attachmentFiles[field['id']];
        if (files == null || files.isEmpty) {
          _showError('${field['label']} wajib diunggah!');
          return false;
        }
      }
    }
    return true;
  }

  void _nextStep() {
    if (_currentStep == 0) {
      if (_isLoadingUnits) return;
      if (_selectedUnitIndex == null) {
        _showError('Silakan pilih Kanal Layanan terlebih dahulu!');
        return;
      }
      if (_selectedSubUnitIndex == null) {
        _showError('Silakan pilih Jenis Layanan terlebih dahulu!');
        return;
      }
      // Load form fields only if switched sub unit or previous offline load failed
      final targetSubUnitId = _selectedSubUnitId ?? 0;
      if (targetSubUnitId > 0) {
        if (_loadedSubUnitId != targetSubUnitId) {
          _loadFormFields(targetSubUnitId);
        } else if (!_isSelectedFormReady) {
          _loadFormFields(
            targetSubUnitId,
            preserveFormData: true,
            forceRefresh: true,
          );
        }
      }
    }

    if (_currentStep == 1 && !_validateStep2Fields()) {
      return;
    }

    if (_currentStep == 2 && !_validateStep3Uploads()) {
      return;
    }

    if (_currentStep < _totalSteps - 1) {
      _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      _submitTicket();
    }
  }

  void _prevStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      Navigator.pop(context);
    }
  }

  void _showError(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade600),
    );
  }

  String _ensureSubmissionQueueId() {
    return _submissionQueueId ??=
        'q_${DateTime.now().microsecondsSinceEpoch}_${_idRand.nextInt(900000) + 100000}';
  }

  Future<void> _submitTicket() async {
    if (_isSubmitting) return;
    if (!_validateStep2Fields() || !_validateStep3Uploads()) {
      return;
    }
    setState(() => _isSubmitting = true);
    final payload = _buildTicketPayload();
    final queueId = _ensureSubmissionQueueId();

    // Offline: simpan ke antrian persisten, kirim otomatis saat online
    if (!ref.read(connectivityProvider)) {
      final saved = await _queueTicket(payload, queueId: queueId);
      if (mounted) {
        setState(() => _isSubmitting = false);
        _finishToQueue(saved);
      }
      return;
    }

    final result = await _ticketService.createTicket(
      subUnitId: payload['subUnitId'] as int,
      formData: (payload['formData'] as Map).cast<String, dynamic>(),
      priority: payload['priority'] as String,
      attachments: _attachmentFiles.isNotEmpty ? _attachmentFiles : null,
      idempotencyKey: queueId,
    );

    if (mounted) {
      setState(() => _isSubmitting = false);

      if (result['success']) {
        if (_isEditingQueue) {
          await PendingTicketService().deleteItem(widget.initialPendingTicket!.queueId);
        } else if (Hive.isBoxOpen('ticket_drafts')) {
          Hive.box('ticket_drafts').clear();
        }

        // Invalidate ticket & monitor cache so new ticket & reservation schedule appear immediately
        CacheService.removeByPrefix('ticket_list_');
        CacheService.remove(CacheService.monitorAssetsKey());
        CacheService.remove(CacheService.monitorCalendarKey());

        // Add the new ticket to provider and refresh admin, monitor & dashboard
        if (result['data'] != null) {
          try {
            final newTicket = TicketModel.safeFromJson(result['data']);
            ref.read(userTicketProvider.notifier).addTicket(newTicket);
          } catch (_) {
            ref.read(userTicketProvider.notifier).refresh();
          }
        } else {
          ref.read(userTicketProvider.notifier).refresh();
        }
        ref.read(adminTicketProvider.notifier).refresh();
        ref.read(monitorProvider.notifier).refresh();
        ref.invalidate(dashboardRepositoryProvider);

        if (mounted) {
          await showTicketSuccessDialog(context);
          if (mounted) {
            context.pop(); // close screen
          }
        }
      } else {
        final statusCode = result['statusCode'] as int?;
        final message = result['message']?.toString() ?? 'Gagal membuat tiket';
        final shouldQueueOffline = result['isNetworkError'] == true ||
            (statusCode != null && statusCode >= 500) ||
            statusCode == 401;

        if (shouldQueueOffline) {
          // Koneksi/server/sesi bermasalah saat mengirim -> simpan aman di HP
          final saved = await _queueTicket(payload, queueId: queueId);
          if (mounted) _finishToQueue(saved, serverUnavailable: statusCode != 401);
        } else {
          _showError(message);
        }
      }
    }
  }

  Map<String, dynamic> _buildTicketPayload() {
    final unit = _units[_selectedUnitIndex!];
    final subUnit = unit['sub_units'][_selectedSubUnitIndex!];

    final Map<String, dynamic> formDataPayload = {};
    final Map<String, String> fieldLabels = {};
    for (var field in _formFields) {
      if (_isFieldVisible(field) && _formData.containsKey(field['id'])) {
        final fieldId = field['id'].toString();
        formDataPayload[fieldId] = _formData[fieldId];
        final label = field['label']?.toString().trim() ?? '';
        if (label.isNotEmpty) {
          fieldLabels[fieldId] = label;
        }
      }
    }

    String priority = 'normal';
    for (var field in _formFields) {
      final val = _formData[field['id']];
      if (val is String) {
        final lower = val.toLowerCase();
        if (lower == 'mendesak' || lower == 'urgent' || lower == 'tinggi' || lower == 'high') {
          priority = 'high';
        } else if (lower == 'rendah' || lower == 'low') {
          priority = 'low';
        }
      }
    }

    return {
      'subUnitId': subUnit['id'] is int
          ? subUnit['id'] as int
          : int.tryParse(subUnit['id'].toString()) ?? 0,
      'formData': formDataPayload,
      'fieldLabels': fieldLabels,
      'priority': priority,
      'unit_name': (unit['nama'] ?? unit['name'] ?? '').toString(),
      'sub_unit_name': (subUnit['nama_layanan'] ?? subUnit['name'] ?? '').toString(),
    };
  }

  Future<PendingTicketItem> _queueTicket(
    Map<String, dynamic> payload, {
    required String queueId,
  }) {
    return PendingTicketService().enqueueTicket(
      existingQueueId: queueId,
      subUnitId: payload['subUnitId'] as int,
      unitName: payload['unit_name']?.toString() ?? 'Layanan',
      subUnitName: payload['sub_unit_name']?.toString() ?? 'Tiket Offline',
      priority: payload['priority']?.toString() ?? 'normal',
      formData: (payload['formData'] as Map).cast<String, dynamic>(),
      fieldLabels: (payload['fieldLabels'] as Map).cast<String, String>(),
      attachments: _attachmentFiles.isNotEmpty ? _attachmentFiles : null,
    );
  }

  void _finishToQueue(
    PendingTicketItem savedItem, {
    bool serverUnavailable = false,
  }) {
    if (!_isEditingQueue && Hive.isBoxOpen('ticket_drafts')) {
      Hive.box('ticket_drafts').clear();
    }
    final attachmentInfo = savedItem.attachmentCount > 0
        ? ' (${savedItem.attachmentCount} lampiran ikut tersimpan aman di HP)'
        : '';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.cloud_done_outlined, color: AppTheme.warning),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Tiket Tersimpan di HP',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Text(
          'Tiket "${savedItem.subUnitName}"$attachmentInfo disimpan di antrean offline HP karena ${serverUnavailable ? 'koneksi atau server belum merespons' : 'koneksi sedang terputus'}.\n\nTiket akan dikirim otomatis saat terhubung ke server lagi dan dapat dipantau di halaman Tiket Saya.',
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (mounted) context.pop();
            },
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 44),
              backgroundColor: AppTheme.brilliantBlue,
              foregroundColor: Colors.white,
            ),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickFile(String fieldId, String type) async {
    final currentFiles = _attachmentFiles[fieldId] ?? [];
    if (currentFiles.length >= 3) {
      _showError('Maksimal 3 file yang diizinkan!');
      return;
    }

    Future<void> processFiles(List<XFile> files) async {
      final valid = <XFile>[];
      for (final file in files) {
        if ((_attachmentFiles[fieldId]?.length ?? 0) + valid.length >=
            AttachmentService.maxAttachmentCount) {
          _showError('Maksimal ${AttachmentService.maxAttachmentCount} file yang diizinkan!');
          break;
        }
        final len = await file.length();
        if (len > AttachmentService.maxAttachmentBytes) {
          _showError('${file.name}: ukuran file maksimal 3MB!');
          continue;
        }
        valid.add(file);
      }
      if (valid.isNotEmpty && mounted) {
        setState(() {
          _attachmentFiles[fieldId] = [...(_attachmentFiles[fieldId] ?? []), ...valid];
          _saveDraft();
        });
      }
    }

    Future<void> pickAndMaybeAnnotateImage(ImageSource source) async {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        imageQuality: 85,
      );
      if (image == null) return;

      if (mounted) {
        final shouldDoodle = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.draw_rounded, color: AppTheme.oceanWater),
                SizedBox(width: 8),
                Text('Tandai / Coret Foto?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: const Text(
              'Apakah Anda ingin mencoret atau menandai bagian masalah pada foto sebelum dilampirkan?',
              style: TextStyle(fontSize: 13),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Langsung Lampirkan', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.draw_rounded, size: 16),
                label: const Text('Coret & Tandai'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.oceanWater,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        );

        if (shouldDoodle == true && mounted) {
          final annotated = await ImageDoodleScreen.annotate(context, image);
          if (annotated != null) {
            await processFiles([annotated]);
            return;
          }
        }
      }
      await processFiles([image]);
    }

    if (type == 'upload_gambar') {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.camera_alt, color: Color(0xFF0284C7)),
                  ),
                  title: const Text('Kamera', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Ambil foto langsung', style: TextStyle(fontSize: 12)),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFCE7F3), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.photo_library, color: Color(0xFFDB2777)),
                  ),
                  title: const Text('Galeri Foto', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Pilih foto dari perangkat', style: TextStyle(fontSize: 12)),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
              ],
            ),
          ),
        ),
      );

      if (source != null) {
        await pickAndMaybeAnnotateImage(source);
      }
    } else {
      final choice = await showModalBottomSheet<String>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.insert_drive_file_rounded, color: Color(0xFFD97706)),
                  ),
                  title: const Text('Dokumen & File', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('PDF, Word, Excel, PPT, CSV, ZIP, dll.', style: TextStyle(fontSize: 12)),
                  onTap: () => Navigator.pop(ctx, 'dokumen'),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.camera_alt, color: Color(0xFF0284C7)),
                  ),
                  title: const Text('Kamera', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Ambil foto langsung', style: TextStyle(fontSize: 12)),
                  onTap: () => Navigator.pop(ctx, 'kamera'),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFCE7F3), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.photo_library, color: Color(0xFFDB2777)),
                  ),
                  title: const Text('Galeri Foto', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Pilih foto dari perangkat', style: TextStyle(fontSize: 12)),
                  onTap: () => Navigator.pop(ctx, 'galeri'),
                ),
              ],
            ),
          ),
        ),
      );

      if (choice == 'kamera') {
        await pickAndMaybeAnnotateImage(ImageSource.camera);
      } else if (choice == 'galeri') {
        await pickAndMaybeAnnotateImage(ImageSource.gallery);
      } else if (choice == 'dokumen') {
        final remaining = AttachmentService.maxAttachmentCount - currentFiles.length;
        final picked = await AttachmentService.pickDocumentFiles(maxSelectable: remaining);
        if (!mounted) return;
        if (picked.files.isNotEmpty) {
          await processFiles(picked.files);
        }
        if (picked.warning != null && mounted) {
          _showError(picked.warning!);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(connectivityProvider, (prev, next) {
      if (prev == false && next == true) {
        if (_units.isEmpty && !_isLoadingUnits) {
          _loadServices(forceRefresh: true);
        }
        final subId = _selectedSubUnitId;
        if (subId != null && subId > 0 && !_isSelectedFormReady && !_isLoadingFields) {
          _loadFormFields(subId, preserveFormData: true, forceRefresh: true);
        }
      }
    });

    final bool isStep1Blocked = _currentStep == 1 &&
        (_isLoadingFields || !_isSelectedFormReady || _hasScheduleConflict);
    final String nextButtonLabel;
    if (_currentStep == 1) {
      if (_isLoadingFields) {
        nextButtonLabel = 'Memuat Formulir...';
      } else if (!_isSelectedFormReady) {
        nextButtonLabel = 'Formulir Belum Tersedia';
      } else if (_hasScheduleConflict) {
        nextButtonLabel = 'Jadwal Bentrok';
      } else {
        nextButtonLabel = 'Langkah Selanjutnya';
      }
    } else {
      nextButtonLabel =
          _currentStep == _totalSteps - 1 ? 'Kirim Tiket' : 'Langkah Selanjutnya';
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(_stepTitles[_currentStep], style: const TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        leading: IconButton(
          icon: Icon(_currentStep == 0 ? Icons.close : Icons.arrow_back),
          onPressed: _prevStep,
        ),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          if (widget.initialLocationNote != null &&
              widget.initialLocationNote!.trim().isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.oceanWater.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.oceanWater.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 18,
                    color: AppTheme.oceanWater,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Lokasi laporan: ${widget.initialLocationNote!.trim()}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_isEditingQueue &&
              widget.initialPendingTicket!.status == PendingTicketStatus.failed &&
              (widget.initialPendingTicket!.lastError?.trim().isNotEmpty ?? false))
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFB91C1C)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Alasan gagal sebelumnya: ${widget.initialPendingTicket!.lastError!}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB91C1C),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Glassmorphism Stepper Indicator
          ClipRRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.6),
                  border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
                ),
                child: Row(
                  children: List.generate(_totalSteps, (index) {
                    return Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: EdgeInsets.only(right: index == _totalSteps - 1 ? 0 : 8),
                        height: 4,
                        decoration: BoxDecoration(
                          color: index <= _currentStep ? AppTheme.oceanWater : Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),

          // Pages
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (index) {
                setState(() => _currentStep = index);
              },
              children: [
                _buildStep1ChooseService(),
                _buildStep2Form(),
                _buildStep3Attachment(),
                _buildStep4Review(),
              ],
            ),
          ),

          // Bottom Navigation
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: SafeArea(
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (_isSubmitting || isStep1Blocked) ? null : _nextStep,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    backgroundColor: AppTheme.brilliantBlue,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    disabledForegroundColor: Colors.grey.shade500,
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(
                          nextButtonLabel,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============ STEP 1: Choose Service ============
  Widget _buildStep1ChooseService() {
    if (_isLoadingUnits) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShimmerBox(height: 24, width: 150),
            SizedBox(height: 12),
            ShimmerBox(height: 80, width: double.infinity, radius: 16),
            SizedBox(height: 12),
            ShimmerBox(height: 80, width: double.infinity, radius: 16),
            SizedBox(height: 12),
            ShimmerBox(height: 80, width: double.infinity, radius: 16),
          ],
        ),
      );
    }

    if (_units.isEmpty) {
      final isOnline = ref.read(connectivityProvider);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isOnline ? Icons.inbox_outlined : Icons.wifi_off_rounded,
                size: 64,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: 16),
              Text(
                isOnline
                    ? 'Tidak ada layanan tersedia'
                    : 'Daftar layanan belum tersimpan untuk mode offline',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                isOnline
                    ? 'Tekan Muat Ulang untuk mengambil layanan terbaru.'
                    : 'Hubungkan ke internet sejenak lalu tekan Muat Ulang agar layanan tersimpan otomatis.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12.5),
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () {
                  setState(() => _isLoadingUnits = true);
                  _loadServices(forceRefresh: true);
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Muat Ulang Layanan'),
              ),
            ],
          ),
        ),
      );
    }

    final currentSubUnits = _selectedUnitIndex != null
        ? (_units[_selectedUnitIndex!]['sub_units'] as List<Map<String, dynamic>>)
        : <Map<String, dynamic>>[];

    final unitIcons = [
      Icons.computer, Icons.business, Icons.people, Icons.build,
      Icons.local_shipping, Icons.school, Icons.settings, Icons.security,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kanal Layanan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),
          ...List.generate(_units.length, (index) {
            final unit = _units[index];
            final isSelected = _selectedUnitIndex == index;
            final icon = unitIcons[index % unitIcons.length];

            return Card(
              elevation: isSelected ? 4 : 0,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isSelected ? AppTheme.oceanWater : Colors.grey.shade200,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: InkWell(
                onTap: () {
                  setState(() {
                    _selectedUnitIndex = index;
                    _selectedSubUnitIndex = null;
                    _saveDraft();
                  });
                },
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isSelected ? AppTheme.oceanWater : AppTheme.oceanWater.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: isSelected ? Colors.white : AppTheme.oceanWater),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              unit['nama'] as String,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: isSelected ? AppTheme.oceanWater : Colors.black87,
                              ),
                            ),
                            if ((unit['deskripsi'] as String).isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(unit['deskripsi'] as String, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                            ],
                          ],
                        ),
                      ),
                      Icon(
                        isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: isSelected ? AppTheme.oceanWater : Colors.grey.shade400,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

          if (_selectedUnitIndex != null) ...[
            const SizedBox(height: 24),
            const Text('Jenis Layanan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            if (currentSubUnits.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Tidak ada sub layanan untuk kanal ini', style: TextStyle(color: Colors.grey.shade500)),
              )
            else
              ...List.generate(currentSubUnits.length, (index) {
                final subUnit = currentSubUnits[index];
                final isSelected = _selectedSubUnitIndex == index;
                final subId = subUnit['id'] is int
                    ? subUnit['id'] as int
                    : int.tryParse(subUnit['id']?.toString() ?? '');
                final hasCachedForm = subId != null &&
                    (CacheService.getWithMeta(CacheService.formFieldsKey(subId)) !=
                            null ||
                        subUnit['form_fields'] is List);
                final isOnline = ref.watch(connectivityProvider);
                final desc = (subUnit['deskripsi'] as String? ?? '').trim();

                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected ? AppTheme.oceanWater : Colors.grey.shade200,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: ListTile(
                    onTap: () => setState(() { _selectedSubUnitIndex = index; _saveDraft(); }),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    title: Text(
                      subUnit['nama_layanan'] as String,
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? AppTheme.oceanWater : Colors.black87,
                      ),
                    ),
                    subtitle: (desc.isNotEmpty || (!isOnline && !hasCachedForm))
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (desc.isNotEmpty)
                                Text(desc, style: const TextStyle(fontSize: 12)),
                              if (!isOnline && !hasCachedForm)
                                const Padding(
                                  padding: EdgeInsets.only(top: 3),
                                  child: Text(
                                    'Butuh internet untuk mengunduh form pertama kali',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFB45309),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          )
                        : null,
                    trailing: Icon(
                      isSelected ? Icons.check_circle : Icons.circle_outlined,
                      color: isSelected ? AppTheme.oceanWater : Colors.grey.shade300,
                    ),
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }

  // ============ STEP 2: Dynamic Form ============
  Widget _buildStep2Form() {
    if (_isLoadingFields) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShimmerBox(height: 20, width: 120),
            SizedBox(height: 8),
            ShimmerBox(height: 50, width: double.infinity, radius: 16),
            SizedBox(height: 24),
            ShimmerBox(height: 20, width: 150),
            SizedBox(height: 8),
            ShimmerBox(height: 50, width: double.infinity, radius: 16),
          ],
        ),
      );
    }

    if (!_isFieldsSchemaLoaded || _fieldsLoadFailedOffline) {
      final selectedSubUnitId = _selectedSubUnitId;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_rounded, size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 14),
              Text(
                'Formulir layanan ini belum tersimpan untuk mode offline',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                'Hubungkan ke internet sejenak lalu tekan Muat Ulang Form untuk mengunduh struktur isian.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12.5),
              ),
              if (selectedSubUnitId != null) ...[
                const SizedBox(height: 14),
                TextButton.icon(
                  onPressed: () {
                    ref.read(connectivityProvider.notifier).checkNow();
                    _loadFormFields(
                      selectedSubUnitId,
                      preserveFormData: true,
                      forceRefresh: true,
                    );
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Muat Ulang Form'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (_formFields.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _uploadFields.isNotEmpty
                ? 'Layanan ini tidak memiliki isian teks. Tekan Langkah Selanjutnya untuk mengunggah lampiran.'
                : 'Tidak ada field formulir untuk layanan ini.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    final currentSubUnit = (_selectedUnitIndex != null && _selectedSubUnitIndex != null)
        ? _units[_selectedUnitIndex!]['sub_units'][_selectedSubUnitIndex!]
        : null;
    final isMonitored = currentSubUnit?['is_monitored'] == true;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isMonitored && currentSubUnit != null) ...[
            AssetBookingScheduleWidget(
              subUnit: currentSubUnit,
              formData: _formData,
              formFields: _formFields,
              onConflictChanged: (hasConflict, conflictMessage) {
                if (_hasScheduleConflict != hasConflict || _scheduleConflictMessage != conflictMessage) {
                  setState(() {
                    _hasScheduleConflict = hasConflict;
                    _scheduleConflictMessage = conflictMessage;
                  });
                }
              },
            ),
            const SizedBox(height: 24),
          ],
          ..._formFields.where((f) => _isFieldVisible(f)).map((field) {
            final isChild = field['parent_field_id'] != null &&
                field['parent_field_id'].toString().isNotEmpty;
            return Padding(
              key: ValueKey('field_${field['id']}'),
              padding: const EdgeInsets.only(bottom: 24),
              child: isChild
                  ? Container(
                      margin: const EdgeInsets.only(left: 10),
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50.withValues(alpha: 0.45),
                        borderRadius: const BorderRadius.only(
                          topRight: Radius.circular(12),
                          bottomRight: Radius.circular(12),
                        ),
                        border: Border(
                          left: BorderSide(color: Colors.orange.shade400, width: 3),
                        ),
                      ),
                      child: _buildDynamicField(field),
                    )
                  : _buildDynamicField(field),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDynamicField(Map<String, dynamic> field) {
    final String id = field['id'];
    final String label = field['label'];
    final bool isRequired = field['required'] == true;
    final String type = field['type'];
    final List<String> options = field['options'] ?? [];

    Widget inputWidget;

    switch (type) {
      case 'dropdown':
      case 'radio':
        // Nilai draf bisa berasal dari versi formulir lama; hanya pakai jika
        // masih ada di opsi (menghindari assert DropdownButton).
        final saved = _formData[id];
        final selected = saved is String && options.contains(saved) ? saved : null;
        if (options.isEmpty) {
          inputWidget = TextFormField(
            key: ValueKey('$id:empty'),
            enabled: false,
            decoration: _inputDecoration().copyWith(
              hintText: 'Opsi belum tersedia, hubungi admin',
              suffixIcon: const Icon(Icons.block_rounded, size: 18),
            ),
          );
          break;
        }
        inputWidget = DropdownButtonFormField<String>(
          // Opsi bisa berubah saat katalog dimuat ulang; kunci ini membuang
          // state FormField lama yang nilainya tak ada lagi di items.
          key: ValueKey('$id:${options.join('|')}'),
          initialValue: selected,
          decoration: _inputDecoration(),
          hint: const Text('Pilih opsi...'),
          items: options
              .toSet()
              .map((opt) => DropdownMenuItem(value: opt, child: Text(opt)))
              .toList(),
          onChanged: (val) { setState(() { _formData[id] = val; _saveDraft(); }); },
        );
        break;
      case 'checkbox':
        inputWidget = CheckboxListTile(
          title: Text('Ya, ${label.toLowerCase()}', style: const TextStyle(fontSize: 14)),
          value: _formData[id] == true,
          onChanged: (val) { setState(() { _formData[id] = val; _saveDraft(); }); },
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          dense: true,
        );
        break;
      case 'multi_pilih':
        final rawSelected = _formData[id];
        final selectedList = rawSelected is List
            ? rawSelected.map((e) => e.toString()).toList()
            : <String>[];
        inputWidget = Column(
          children: options.map((opt) {
            return CheckboxListTile(
              title: Text(opt, style: const TextStyle(fontSize: 14)),
              value: selectedList.contains(opt),
              onChanged: (val) {
                setState(() {
                  if (val == true) {
                    if (!selectedList.contains(opt)) {
                      _formData[id] = [...selectedList, opt];
                    }
                  } else {
                    _formData[id] = selectedList.where((e) => e != opt).toList();
                  }
                  _saveDraft();
                });
              },
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              dense: true,
            );
          }).toList(),
        );
        break;
      case 'nominal_rp':
      case 'angka':
        inputWidget = TextFormField(
          key: ValueKey('input_$id'),
          initialValue: _formData[id]?.toString() ?? '',
          keyboardType: TextInputType.number,
          decoration: _inputDecoration().copyWith(
            prefixText: type == 'nominal_rp' ? 'Rp ' : null,
            hintText: 'Ketik angka...',
          ),
          onChanged: (val) { setState(() { _formData[id] = val; }); _saveDraft(); },
        );
        break;
      case 'tanggal':
        inputWidget = InkWell(
          onTap: () async {
            final currentSubUnit = (_selectedUnitIndex != null && _selectedSubUnitIndex != null)
                ? _units[_selectedUnitIndex!]['sub_units'][_selectedSubUnitIndex!]
                : null;
            final minDate = BookingScheduleValidator.getMinimumDate(
              subUnit: currentSubUnit,
              formFields: _formFields,
              formData: _formData,
              fieldId: id,
            );
            final firstDate = minDate ?? DateTime(2020);
            final parsedCurrent = BookingScheduleValidator.parseDateOnly(_formData[id]?.toString());
            var initialDate = parsedCurrent ?? minDate ?? DateTime.now();
            if (initialDate.isBefore(firstDate)) initialDate = firstDate;
            final date = await showDatePicker(
              context: context,
              initialDate: initialDate,
              firstDate: firstDate,
              lastDate: DateTime(2030),
            );
            if (date != null) {
              setState(() { _formData[id] = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'; _saveDraft(); });
            }
          },
          child: InputDecorator(
            decoration: _inputDecoration().copyWith(
              suffixIcon: const Icon(Icons.calendar_today, size: 18),
            ),
            child: Text(
              _formData[id] ?? 'Pilih tanggal...',
              style: TextStyle(color: _formData[id] != null ? Colors.black87 : Colors.grey.shade400),
            ),
          ),
        );
        break;
      case 'waktu':
        inputWidget = InkWell(
          onTap: () async {
            final existingMinutes = BookingScheduleValidator.parseMinutesOfDay(_formData[id]?.toString());
            final initialTime = existingMinutes != null
                ? TimeOfDay(hour: existingMinutes ~/ 60, minute: existingMinutes % 60)
                : TimeOfDay.now();
            final time = await showTimePicker(context: context, initialTime: initialTime);
            if (time != null) {
              setState(() { _formData[id] = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}'; _saveDraft(); });
            }
          },
          child: InputDecorator(
            decoration: _inputDecoration().copyWith(
              suffixIcon: const Icon(Icons.access_time, size: 18),
            ),
            child: Text(
              _formData[id] ?? 'Pilih waktu...',
              style: TextStyle(color: _formData[id] != null ? Colors.black87 : Colors.grey.shade400),
            ),
          ),
        );
        break;
      case 'datetime':
        inputWidget = InkWell(
          onTap: () async {
            final currentSubUnit = (_selectedUnitIndex != null && _selectedSubUnitIndex != null)
                ? _units[_selectedUnitIndex!]['sub_units'][_selectedSubUnitIndex!]
                : null;
            final minDate = BookingScheduleValidator.getMinimumDate(
              subUnit: currentSubUnit,
              formFields: _formFields,
              formData: _formData,
              fieldId: id,
            );
            final firstDate = minDate ?? DateTime(2020);
            final parsedCurrent = BookingScheduleValidator.parseDateOnly(_formData[id]?.toString());
            var initialDate = parsedCurrent ?? minDate ?? DateTime.now();
            if (initialDate.isBefore(firstDate)) initialDate = firstDate;
            final date = await showDatePicker(context: context, initialDate: initialDate, firstDate: firstDate, lastDate: DateTime(2030));
            if (date != null && mounted) {
              final existingMinutes = BookingScheduleValidator.parseMinutesOfDay(_formData[id]?.toString());
              final initialTime = existingMinutes != null
                  ? TimeOfDay(hour: existingMinutes ~/ 60, minute: existingMinutes % 60)
                  : TimeOfDay.now();
              final time = await showTimePicker(context: context, initialTime: initialTime);
              if (time != null) {
                setState(() { _formData[id] = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}'; _saveDraft(); });
              }
            }
          },
          child: InputDecorator(
            decoration: _inputDecoration().copyWith(
              suffixIcon: const Icon(Icons.event, size: 18),
            ),
            child: Text(
              _formData[id] ?? 'Pilih tanggal & waktu...',
              style: TextStyle(color: _formData[id] != null ? Colors.black87 : Colors.grey.shade400),
            ),
          ),
        );
        break;
      case 'info_peraturan':
        inputWidget = Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.blue.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: Colors.blue.shade700))),
            ],
          ),
        );
        break;
      case 'teks_panjang':
      case 'textarea':
        inputWidget = TextFormField(
          key: ValueKey('input_$id'),
          initialValue: _formData[id]?.toString() ?? '',
          maxLines: 4,
          decoration: _inputDecoration().copyWith(hintText: 'Ketik di sini...'),
          onChanged: (val) { setState(() { _formData[id] = val; }); _saveDraft(); },
        );
        break;
      case 'teks_pendek':
      case 'text':
      default:
        inputWidget = TextFormField(
          key: ValueKey('input_$id'),
          initialValue: _formData[id]?.toString() ?? '',
          maxLines: 1,
          decoration: _inputDecoration().copyWith(hintText: 'Ketik di sini...'),
          onChanged: (val) { setState(() { _formData[id] = val; }); _saveDraft(); },
        );
    }

    if (type == 'info_peraturan') {
      return inputWidget;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            if (isRequired) const Text(' *', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ],
        ),
        if (type != 'checkbox') const SizedBox(height: 8),
        inputWidget,
      ],
    );
  }

  InputDecoration _inputDecoration() {
    return InputDecoration(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.grey.shade300)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.grey.shade300)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppTheme.oceanWater, width: 2)),
      isDense: true,
    );
  }

  // ============ STEP 3: Attachment ============
  Widget _buildStep3Attachment() {
    final visibleUploads = _uploadFields.where((f) => _isFieldVisible(f)).toList();

    if (visibleUploads.isEmpty) {
      return const Center(child: Text('Tidak ada lampiran yang dibutuhkan untuk layanan ini.', style: TextStyle(color: Colors.grey)));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: visibleUploads.map((field) {
          final String id = field['id'];
          final String label = field['label'];
          final bool isRequired = field['required'] == true;
          final String type = field['type'];
          final List<XFile> currentFiles = _attachmentFiles[id] ?? [];

          return Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                    if (isRequired) const Text(' *', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  type == 'upload_gambar'
                      ? 'Format: JPG, JPEG, PNG, WEBP (Maks. 3MB)'
                      : 'Format: ${AttachmentService.supportedFormatsSummary} (Maks. 3MB)',
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                ),
                const SizedBox(height: 12),

                // Upload Box
                InkWell(
                  onTap: () => _pickFile(id, type),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppTheme.oceanWater),
                      borderRadius: BorderRadius.circular(16),
                      color: AppTheme.oceanWater.withValues(alpha: 0.05),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          type == 'upload_gambar' ? Icons.camera_alt : Icons.cloud_upload_outlined,
                          size: 32,
                          color: AppTheme.oceanWater,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          type == 'upload_gambar'
                              ? 'Ambil foto atau pilih dari galeri'
                              : 'Pilih dokumen, foto, atau file',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),

                // File List
                if (currentFiles.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      children: currentFiles.asMap().entries.map((entry) {
                        final file = entry.value;
                        final fileName = file.name;
                        final visual = AttachmentService.fileVisual(fileName);
                        final isImg = AttachmentService.isImage(fileName);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: visual.bgColor,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(visual.icon, size: 18, color: visual.color),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  fileName,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isImg) ...[
                                TextButton.icon(
                                  onPressed: () async {
                                    final annotated = await ImageDoodleScreen.annotate(context, file);
                                    if (annotated != null && mounted) {
                                      setState(() {
                                        _attachmentFiles[id]![entry.key] = annotated;
                                        _saveDraft();
                                      });
                                    }
                                  },
                                  icon: const Icon(Icons.draw_rounded, size: 15, color: AppTheme.oceanWater),
                                  label: const Text(
                                    'Coret',
                                    style: TextStyle(fontSize: 11.5, color: AppTheme.oceanWater, fontWeight: FontWeight.bold),
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                              IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red, size: 18),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () {
                                  setState(() {
                                    _attachmentFiles[id]!.removeAt(entry.key);
                                    _saveDraft();
                                  });
                                },
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // ============ STEP 4: Review & Submit ============
  Widget _buildStep4Review() {
    final currentUnit = _selectedUnitIndex != null ? _units[_selectedUnitIndex!] : null;
    final currentSubUnit = (_selectedUnitIndex != null && _selectedSubUnitIndex != null)
        ? _units[_selectedUnitIndex!]['sub_units'][_selectedSubUnitIndex!]
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildReviewSection(
            title: 'Pilihan Layanan',
            icon: Icons.support_agent,
            children: [
              _buildReviewRow('Kanal Layanan', currentUnit?['nama'] as String? ?? '-'),
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1)),
              _buildReviewRow('Jenis Layanan', currentSubUnit?['nama_layanan'] as String? ?? '-'),
            ],
          ),
          const SizedBox(height: 16),

          if (_formFields.where((f) => _isFieldVisible(f)).isNotEmpty)
            _buildReviewSection(
              title: 'Isian Detail',
              icon: Icons.list_alt,
              children: _formFields.where((f) => _isFieldVisible(f)).map((field) {
                final val = _formData[field['id']];
                String displayVal = '-';
                if (field['type'] == 'checkbox') {
                  displayVal = val == true ? 'Ya' : 'Tidak';
                } else if (field['type'] == 'multi_pilih') {
                  displayVal = (val as List?)?.join(', ') ?? '-';
                } else if (field['type'] == 'nominal_rp') {
                  displayVal = val != null && val != '' ? 'Rp $val' : '-';
                } else {
                  displayVal = val?.toString() ?? '-';
                }

                return Column(
                  children: [
                    _buildReviewRow(field['label'], displayVal.isEmpty ? '-' : displayVal),
                    if (field != _formFields.where((f) => _isFieldVisible(f)).last)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1)),
                  ],
                );
              }).toList(),
            ),
          const SizedBox(height: 16),

          if (_uploadFields.where((f) => _isFieldVisible(f)).isNotEmpty)
            _buildReviewSection(
              title: 'Lampiran',
              icon: Icons.attachment,
              children: _uploadFields.where((f) => _isFieldVisible(f)).map((field) {
                final files = _attachmentFiles[field['id']] ?? [];
                final fileNames = files
                    .map((f) => f.name.trim().isNotEmpty
                        ? f.name.trim()
                        : f.path.split(RegExp(r'[/\\]')).last)
                    .join(', ');
                return Column(
                  children: [
                    _buildReviewRow(field['label'], files.isEmpty ? 'Belum diunggah' : '${files.length} file'),
                    if (fileNames.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(fileNames, style: TextStyle(fontSize: 11, color: Colors.grey.shade500), textAlign: TextAlign.right),
                        ),
                      ),
                    if (field != _uploadFields.where((f) => _isFieldVisible(f)).last)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1)),
                  ],
                );
              }).toList(),
            ),

          const SizedBox(height: 24),
          Row(
            children: [
              Icon(Icons.info_outline, size: 16, color: Colors.blue.shade700),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pastikan semua data sudah benar sebelum mengirim tiket.',
                  style: TextStyle(fontSize: 12, color: Colors.blue.shade700, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReviewSection({required String title, required IconData icon, required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: AppTheme.oceanWater),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: value == 'Belum diunggah' || value == '-' ? Colors.red.shade400 : Colors.black87,
            ),
          ),
        ),
      ],
    );
  }
}
