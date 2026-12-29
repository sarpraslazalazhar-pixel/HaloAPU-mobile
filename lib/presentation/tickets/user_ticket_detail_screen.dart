import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:halo_apu_mobile/core/services/attachment_service.dart';
import 'package:halo_apu_mobile/presentation/widgets/auth_attachment_image.dart';
import 'package:halo_apu_mobile/core/utils/date_formatter.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'providers/user_ticket_provider.dart';
import 'providers/admin_ticket_provider.dart';
import 'package:halo_apu_mobile/core/storage/secure_storage_helper.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/csat_provider.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/monitor_provider.dart';
import 'package:halo_apu_mobile/presentation/ratings/providers/rating_provider.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/data/api/network_resilience.dart';
import 'package:halo_apu_mobile/presentation/widgets/offline_banner.dart';
import '../widgets/image_doodle_screen.dart';
import 'widgets/ticket_status_timeline.dart';
import 'widgets/chat_bubble.dart';
import 'widgets/edit_comment_sheet.dart';
import 'widgets/ticket_sla_card.dart';
import 'widgets/equipment_loan_card.dart';
import 'widgets/booking_action_card.dart';
import 'widgets/report_return_asset_sheet.dart';
import 'widgets/revision_request_sheet.dart';
import 'widgets/ticket_edit_history_banner.dart';
import 'widgets/ticket_work_hours_notice.dart';
import 'package:halo_apu_mobile/domain/models/ticket_edit_history_model.dart';

class UserTicketDetailScreen extends ConsumerStatefulWidget {
  final TicketModel ticket;

  const UserTicketDetailScreen({super.key, required this.ticket});

  @override
  ConsumerState<UserTicketDetailScreen> createState() => _UserTicketDetailScreenState();
}

class _UserTicketDetailScreenState extends ConsumerState<UserTicketDetailScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final GlobalKey<NestedScrollViewState> _nestedScrollKey =
      GlobalKey<NestedScrollViewState>();
  final GlobalKey _chatBottomKey = GlobalKey();
  bool _hasInitialChatScroll = false;
  bool _pendingInitialChatScroll = false;
  int? _lastLatestLogId;
  final FocusNode _chatFocusNode = FocusNode();
  final TextEditingController _messageController = TextEditingController();
  Timer? _pollingTimer;
  bool _isSilentRefreshing = false;
  int _detailEpoch = 0;
  bool _pendingForcedRefresh = false;
  bool _isSending = false;
  bool _isLoadingDetail = true;
  bool _isActionLoading = false;
  final TicketService _ticketService = TicketService();

  List<TicketReply> _logs = [];
  List<Map<String, dynamic>> _attachments = [];
  final List<XFile> _replyAttachments = [];
  List<Map<String, dynamic>> _formFields = [];
  Map<String, dynamic> _formData = {};
  Map<String, dynamic>? _csatData;
  int _maxRevisions = 5;
  int _revisionCount = 0;
  bool _isResultAccepted = false;
  bool _isRevisionEnabled = false;
  late TicketModel _currentTicket;
  bool _isAdminUser = false;
  int? _currentAdminId;
  String _currentAdminName = '';
  List<TicketEditHistoryModel> _editHistories = const [];
  TicketWorkHoursInfo? _workHours;
  bool _isResumingWork = false;
  bool get _canCancelAfterHours =>
      _currentTicket.status == TicketStatus.pending &&
      _workHours?.reason == 'paused' &&
      _workHours?.resumeStatus == 'open';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _currentTicket = widget.ticket;

    _chatFocusNode.addListener(() {
      if (_chatFocusNode.hasFocus) {
        _scrollToBottom(collapseWhenShort: true);
      }
    });

    _loadTicketDetail();
    _startPolling();
    _loadRole();
  }

  Future<void> _loadRole() async {
    final role = await SafeSecureStorage.read('user_role');
    final isAdmin = role == 'admin';
    int? adminId;
    String adminName = '';

    if (isAdmin) {
      try {
        String? userDataStr = await SafeSecureStorage.read('user_data');
        if (userDataStr == null || userDataStr.isEmpty) {
          final prefs = await SharedPreferences.getInstance();
          userDataStr = prefs.getString('user_data');
        }
        if (userDataStr != null && userDataStr.isNotEmpty) {
          final decoded = jsonDecode(userDataStr);
          if (decoded is Map) {
            adminId = int.tryParse((decoded['id'] ?? '').toString());
            adminName = decoded['name']?.toString() ??
                decoded['username']?.toString() ??
                '';
          }
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _isAdminUser = isAdmin;
        _currentAdminId = adminId;
        _currentAdminName = adminName;
      });
    }
  }

  void _refreshTicketProviders({bool refreshCsat = false}) {
    if (_isAdminUser) {
      ref.read(adminTicketProvider.notifier).refresh();
    } else {
      ref.read(userTicketProvider.notifier).refresh();
    }
    if (refreshCsat) {
      ref.read(csatProvider.notifier).fetchPendingCsat();
      ref.read(csatProvider.notifier).fetchCsatHistory();
    }
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!NetworkStatus.isOnline) return;
      if (mounted && (_tabController.index == 0 || _workHours != null) && !_isLoadingDetail && !_isSending && !_isSilentRefreshing) {
        _silentRefreshTicketDetail();
      }
    });
  }

  Future<void> _silentRefreshTicketDetail({bool force = false}) async {
    if (_isSilentRefreshing) {
      if (force) _pendingForcedRefresh = true;
      return;
    }
    _isSilentRefreshing = true;
    final startEpoch = _detailEpoch;
    try {
      final result = await _ticketService.getTicketDetail(widget.ticket.id);
      if (!mounted) return;
      if (startEpoch != _detailEpoch) {
        _pendingForcedRefresh = true;
        return;
      }
      if (result['success'] == true && result['data'] is Map) {
        final data = Map<String, dynamic>.from(result['data'] as Map);
        final cacheKey = CacheService.ticketDetailKey(widget.ticket.id);
        await CacheService.put(cacheKey, data, ttlSeconds: 600);
        if (mounted && startEpoch == _detailEpoch) {
          _applyDetailData(data);
        }
      }
    } catch (e) {
      debugPrint('Silent refresh detail gagal: $e');
    } finally {
      _isSilentRefreshing = false;
      if (_pendingForcedRefresh && mounted) {
        _pendingForcedRefresh = false;
        unawaited(_silentRefreshTicketDetail());
      }
    }
  }

  void _applyDetailData(Map<String, dynamic> data) {
    final prevLatestId = _lastLatestLogId;
    final wasNearBottom = _isChatNearBottom();

    _detailEpoch++;
    void apply() {
      // Parse logs
      if (data['logs'] is List) {
        _logs = (data['logs'] as List)
            .whereType<Map>()
            .map<TicketReply>(
              (log) => TicketReply.fromJson(Map<String, dynamic>.from(log)),
            )
            .toList();
      }

      // Parse attachments
      if (data['attachments'] is List) {
        _attachments = (data['attachments'] as List)
            .map<Map<String, dynamic>>((a) => Map<String, dynamic>.from(a as Map))
            .toList();
      }

      // Parse form fields
      if (data['formFields'] is List) {
        _formFields = (data['formFields'] as List)
            .map<Map<String, dynamic>>((f) => Map<String, dynamic>.from(f as Map))
            .toList();
      }

      // Parse form data
      if (data['formData'] is Map) {
        _formData = Map<String, dynamic>.from(data['formData'] as Map);
      }

      // CSAT
      _csatData = data['csat'] is Map ? Map<String, dynamic>.from(data['csat'] as Map) : null;

      _editHistories = TicketEditHistoryModel.listFrom(data['editHistories']);

      // Revision info
      _maxRevisions = int.tryParse((data['maxRevisions'] ?? data['max_revisions'] ?? 5).toString()) ?? 5;
      _revisionCount = int.tryParse((data['revisionCount'] ?? data['revision_count'] ?? 0).toString()) ?? 0;
      _isResultAccepted = (data['isResultAccepted'] ?? data['is_result_accepted']) == true;
      _isRevisionEnabled = (data['isRevisionEnabled'] ?? data['is_revision_enabled']) == true;
      _workHours = TicketWorkHoursInfo.fromJson(data['work_hours'] ?? data['workHours']);
      // Update the current ticket with latest status
      try {
        final updated = TicketModel.safeFromJson(data);
        _currentTicket = updated.copyWith(logs: _logs);
      } catch (_) {
        final newStatus = _parseStatus(data['status']?.toString() ?? _currentTicket.status.name);
        _currentTicket = _currentTicket.copyWith(
          status: newStatus,
          logs: _logs,
          assignedTo: data['assignedTo']?.toString(),
        );
      }
    }

    if (mounted) {
      setState(apply);
    } else {
      apply();
    }

    _handleChatLogsUpdated(
      _logs,
      prevLatestId: prevLatestId,
      wasNearBottom: wasNearBottom,
    );
  }

  Future<void> _loadTicketDetail() async {
    final cacheKey = CacheService.ticketDetailKey(widget.ticket.id);
    try {
      final cached = CacheService.get(cacheKey) ?? CacheService.getStale(cacheKey);
      if (cached is Map) {
        _applyDetailData(Map<String, dynamic>.from(cached));
        if (mounted) {
          setState(() => _isLoadingDetail = false);
        } else {
          _isLoadingDetail = false;
        }
      } else {
        if (mounted) {
          setState(() => _isLoadingDetail = true);
        }
      }

      final result = await _ticketService.getTicketDetail(widget.ticket.id);
      if (!mounted) return;

      final data = result['data'];
      if (result['success'] == true && data is Map) {
        final detail = Map<String, dynamic>.from(data);
        await CacheService.put(cacheKey, detail, ttlSeconds: 600);
        if (!mounted) return;
        _applyDetailData(detail);
      } else if (cached == null &&
          result['message'] != null &&
          !NetworkResilience.isNetworkFailure(result['message'])) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result['message'].toString())),
        );
      }
    } catch (e) {
      debugPrint('Gagal memuat detail tiket ${widget.ticket.id}: $e');
      if (mounted && !NetworkResilience.isNetworkFailure(e)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal memuat detail tiket. Coba muat ulang.')),
        );
      }
    } finally {
      // Spinner tidak boleh menggantung saat request gagal/exception.
      if (mounted) {
        setState(() => _isLoadingDetail = false);
        _flushPendingInitialChatScroll();
      } else {
        _isLoadingDetail = false;
      }
    }
  }

  TicketStatus _parseStatus(String status) {
    switch (status.toLowerCase()) {
      case 'open': return TicketStatus.open;
      case 'on_proses': return TicketStatus.processing;
      case 'solve': return TicketStatus.solved;
      case 'reject': return TicketStatus.rejected;
      case 'dibatalkan': return TicketStatus.cancelled;
      case 'need_revision': return TicketStatus.needRevision;
      case 'pending': return TicketStatus.pending;
      default: return TicketStatus.open;
    }
  }

  bool _isChatNearBottom() {
    final inner = _nestedScrollKey.currentState?.innerController;
    if (inner == null || !inner.hasClients) return true;
    final pos = inner.position;
    return (pos.maxScrollExtent - pos.pixels) <= 160;
  }

  void _handleChatLogsUpdated(
    List<TicketReply> rawLogs, {
    required int? prevLatestId,
    required bool wasNearBottom,
  }) {
    final ordered = TicketReply.sortChronologically(rawLogs);
    final nextLatestId = ordered.isNotEmpty ? ordered.last.id : null;
    _lastLatestLogId = nextLatestId;

    if (ordered.isEmpty) return;

    if (!_hasInitialChatScroll) {
      _pendingInitialChatScroll = true;
      _flushPendingInitialChatScroll();
      return;
    }

    if (nextLatestId != null && nextLatestId != prevLatestId && wasNearBottom) {
      _scrollToBottom();
    }
  }

  void _flushPendingInitialChatScroll() {
    if (!_pendingInitialChatScroll || _isLoadingDetail || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_pendingInitialChatScroll || _isLoadingDetail || !mounted) return;
      if (_tabController.index != 0) return;
      _pendingInitialChatScroll = false;
      _hasInitialChatScroll = true;
      _scrollToBottom(jump: true, remainingSettles: 2);
    });
  }

  void _scrollToBottom({
    bool jump = false,
    bool collapseWhenShort = false,
    int remainingSettles = 0,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _tabController.index != 0) return;

      final nestedState = _nestedScrollKey.currentState;
      final inner = nestedState?.innerController;
      final outer = nestedState?.outerController;

      if (inner != null && inner.hasClients) {
        final innerMax = inner.position.maxScrollExtent;
        if (innerMax > 0) {
          if (outer != null && outer.hasClients) {
            final outerMax = outer.position.maxScrollExtent;
            if (outerMax > 0 && outer.offset < outerMax) {
              outer.jumpTo(outerMax);
            }
          }

          final target = inner.position.maxScrollExtent;
          if (jump) {
            inner.jumpTo(target);
          } else {
            inner.animateTo(
              target,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
            );
          }

          if (jump && remainingSettles > 0) {
            _scrollToBottom(
              jump: true,
              collapseWhenShort: collapseWhenShort,
              remainingSettles: remainingSettles - 1,
            );
          }
          return;
        }
      }

      if (collapseWhenShort && _chatBottomKey.currentContext != null) {
        Scrollable.ensureVisible(
          _chatBottomKey.currentContext!,
          duration: jump ? Duration.zero : const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text) async {
    final message = text.trim().isEmpty && _replyAttachments.isNotEmpty ? '[Lampiran]' : text.trim();
    if (message.isEmpty && _replyAttachments.isEmpty) return;
    if (_isSending) return;

    setState(() => _isSending = true);
    final result = await _ticketService.replyTicket(
      widget.ticket.id, 
      message,
      attachments: _replyAttachments.isNotEmpty ? _replyAttachments : null,
    );
    if (result['success']) {
      _detailEpoch++;
      _messageController.clear();
      _replyAttachments.clear();
      _chatFocusNode.unfocus();
      // Reload the full detail to get the latest logs
      await _loadTicketDetail();
      _scrollToBottom(collapseWhenShort: true);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
      }
    }
    if (mounted) setState(() => _isSending = false);
  }

  Future<void> _showEditCommentSheet(TicketReply reply) async {
    final updated = await EditCommentSheet.show(
      context,
      ticketId: _currentTicket.id,
      reply: reply,
      ticketService: _ticketService,
    );
    if (updated == null || !mounted) return;

    setState(() {
      _detailEpoch++;
      _logs = _logs
          .map((item) => item.id == updated.id ? updated : item)
          .toList();
      _currentTicket = _currentTicket.copyWith(logs: _logs);
    });
    unawaited(_silentRefreshTicketDetail(force: true));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Komentar berhasil diperbarui'),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _resumeWork() async {
    if (_isResumingWork) return;
    setState(() => _isResumingWork = true);

    final result = await _ticketService.resumeWork(_currentTicket.id);
    if (!mounted) return;

    setState(() => _isResumingWork = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['message']?.toString() ??
            (result['success'] == true ? 'Tiket dilanjutkan' : 'Gagal melanjutkan tiket')),
        backgroundColor: result['success'] == true ? AppTheme.success : AppTheme.danger,
      ),
    );

    if (result['success'] == true) {
      await _invalidateTicketCaches();
      await _loadTicketDetail();
      _refreshTicketProviders();
    }
  }

  Future<void> _cancelTicket() async {
    final confirmed = await _showConfirmDialog(
      'Batalkan Tiket',
      'Apakah Anda yakin ingin membatalkan tiket ini? Tindakan ini tidak dapat dibatalkan.',
      confirmText: 'Ya, Batalkan',
      confirmColor: Colors.red,
    );
    if (confirmed != true) return;

    setState(() => _isActionLoading = true);
    final result = await _ticketService.cancelTicket(widget.ticket.id);
    if (mounted) {
      setState(() => _isActionLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? (result['success'] ? 'Tiket dibatalkan' : 'Gagal membatalkan')),
          backgroundColor: result['success'] ? AppTheme.success : Colors.red,
        ),
      );
      if (result['success']) {
        _refreshTicketProviders();
        await _loadTicketDetail();
      }
    }
  }


  Future<void> _invalidateTicketCaches() async {
    final cleanId = _currentTicket.id.replaceAll('-', '');
    await CacheService.remove(CacheService.ticketDetailKey(_currentTicket.id));
    if (cleanId != _currentTicket.id) {
      await CacheService.remove(CacheService.ticketDetailKey(cleanId));
    }
    await CacheService.removeByPrefix('ticket_list_');
  }

  Future<void> _requestRevision() async {
    final res = await RevisionRequestSheet.show(
      context,
      revisionCount: _revisionCount,
      maxRevisions: _maxRevisions,
    );
    if (res == null || !mounted) return;

    setState(() => _isActionLoading = true);
    final result = await _ticketService.requestRevision(
      _currentTicket.id,
      res.note,
      attachments: res.attachments.isNotEmpty ? res.attachments : null,
    );
    if (!mounted) return;
    setState(() => _isActionLoading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['message'] ?? (result['success'] ? 'Permintaan revisi terkirim' : 'Gagal')),
        backgroundColor: result['success'] ? AppTheme.success : Colors.red,
      ),
    );
    if (result['success']) {
      await _invalidateTicketCaches();
      _refreshTicketProviders();
      await _loadTicketDetail();
    }
  }

  Future<void> _acceptResult() async {
    final confirmed = await _showConfirmDialog(
      'Terima Hasil Pekerjaan?',
      'Pastikan hasil pekerjaan sudah sesuai. Setelah diterima, tiket tidak dapat diajukan revisi kembali.',
      confirmText: 'Ya, Terima Hasil',
      confirmColor: AppTheme.success,
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isActionLoading = true);
    final result = await _ticketService.acceptResult(_currentTicket.id);
    if (!mounted) return;
    setState(() => _isActionLoading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['message'] ?? (result['success'] ? 'Hasil pekerjaan diterima' : 'Gagal menerima hasil')),
        backgroundColor: result['success'] ? AppTheme.success : Colors.red,
      ),
    );
    if (result['success']) {
      setState(() => _isResultAccepted = true);
      await _invalidateTicketCaches();
      _refreshTicketProviders(refreshCsat: true);
      await _loadTicketDetail();
      if (mounted && _csatData == null) {
        _showCsatBottomSheet();
      }
    }
  }
  void _showCsatBottomSheet() {
    int selectedRating = 5;
    final commentController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            top: 16,
            left: 24,
            right: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Penilaian Layanan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text('Seberapa puas Anda dengan pelayanan tiket ini?', style: TextStyle(fontSize: 14, color: Colors.grey.shade600), textAlign: TextAlign.center),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  return GestureDetector(
                    onTap: () => setSheetState(() => selectedRating = i + 1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: AnimatedScale(
                        scale: i < selectedRating ? 1.1 : 1.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          i < selectedRating ? Icons.star_rounded : Icons.star_border_rounded,
                          color: i < selectedRating ? const Color(0xFFF59E0B) : Colors.grey.shade300,
                          size: 44,
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: commentController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Tambahkan komentar opsional (kritik/saran)...',
                  hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: isSubmitting ? null : () async {
                  setSheetState(() => isSubmitting = true);
                  final result = await _ticketService.rateTicket(
                    widget.ticket.id,
                    selectedRating,
                    comment: commentController.text.trim(),
                  );
                  setSheetState(() => isSubmitting = false);
                  if (ctx.mounted) Navigator.pop(ctx);
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(result['message'] ?? 'Penilaian berhasil dikirim!'),
                        backgroundColor: result['success'] ? const Color(0xFF10B981) : Colors.red,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    );
                    if (result['success']) {
                      await _invalidateTicketCaches();
                      await ref.read(csatProvider.notifier).markTicketRated(widget.ticket.id);
                      _refreshTicketProviders(refreshCsat: false);
                      ref
                          .read((_isAdminUser ? adminRatingProvider : ratingProvider).notifier)
                          .refresh();
                      await _loadTicketDetail();
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0066FF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: isSubmitting
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Kirim Penilaian', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool?> _showConfirmDialog(String title, String message, {String confirmText = 'Ya', Color confirmColor = AppTheme.oceanWater}) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: confirmColor),
            child: Text(confirmText, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _tabController.dispose();
    _chatFocusNode.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _pickReplyAttachment(String type) async {
    Navigator.pop(context); // Close bottom sheet
    if (_replyAttachments.length >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Maksimal 3 lampiran!')));
      return;
    }

    Future<void> process(XFile f) async {
      final len = await f.length();
      if (len > 3 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ukuran file maksimal 3MB!')));
        }
        return;
      }
      setState(() => _replyAttachments.add(f));
    }

    if (type == 'kamera' || type == 'galeri') {
      final picker = ImagePicker();
      final source = type == 'kamera' ? ImageSource.camera : ImageSource.gallery;
      final image = await picker.pickImage(source: source, maxWidth: 1920, imageQuality: 85);
      if (image != null) {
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
                'Apakah Anda ingin mencoret atau menandai foto sebelum dikirim ke balasan tiket?',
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
              await process(annotated);
              return;
            }
          }
        }
        await process(image);
      }
    } else {
      final remaining = AttachmentService.maxAttachmentCount - _replyAttachments.length;
      final picked = await AttachmentService.pickDocumentFiles(maxSelectable: remaining);
      if (!mounted) return;
      if (picked.files.isNotEmpty) {
        setState(() => _replyAttachments.addAll(picked.files));
      }
      if (picked.warning != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(picked.warning!)),
        );
      }
    }
  }

  void _showAttachmentOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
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
                  onTap: () => _pickReplyAttachment('kamera'),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFCE7F3), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.photo_library, color: Color(0xFFDB2777)),
                  ),
                  title: const Text('Galeri Foto', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Pilih foto dari perangkat', style: TextStyle(fontSize: 12)),
                  onTap: () => _pickReplyAttachment('galeri'),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.insert_drive_file, color: Color(0xFFD97706)),
                  ),
                  title: const Text('Dokumen', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('PDF, Word, Excel, PPT, CSV, ZIP, dll.', style: TextStyle(fontSize: 12)),
                  onTap: () => _pickReplyAttachment('dokumen'),
                ),
              ],
            ),
          ),
        );
      }
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(connectivityProvider, (prev, next) {
      if (prev == false && next == true) {
        _silentRefreshTicketDetail(force: true);
      }
    });
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final canReply = !['solve', 'selesai', 'reject', 'dibatalkan'].contains(_currentTicket.status.name.toLowerCase()) &&
        _currentTicket.status != TicketStatus.solved &&
        _currentTicket.status != TicketStatus.rejected &&
        _currentTicket.status != TicketStatus.cancelled;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.oceanWater),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Detail Tiket #${_currentTicket.id}',
          style: const TextStyle(
            color: AppTheme.oceanWater,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          if (_currentTicket.status == TicketStatus.open || _canCancelAfterHours)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: AppTheme.oceanWater),
              onSelected: (value) {
                if (value == 'cancel') _cancelTicket();
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(
                  value: 'cancel',
                  child: Row(
                    children: [
                      Icon(Icons.cancel_outlined, color: Colors.red, size: 20),
                      SizedBox(width: 8),
                      Text('Batalkan Tiket', style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ],
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh, color: AppTheme.oceanWater),
              onPressed: _loadTicketDetail,
            ),
        ],
      ),
      body: Column(
        children: [
          OfflineBanner(onRetry: _loadTicketDetail),
          Expanded(
            child: _isLoadingDetail
                ? const Center(child: CircularProgressIndicator(color: AppTheme.oceanWater))
                : NestedScrollView(
              key: _nestedScrollKey,
              floatHeaderSlivers: true,
              headerSliverBuilder: (context, innerBoxIsScrolled) {
                return [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Column(
                        children: [
                          if (_workHours != null) ...[
                            TicketWorkHoursNotice(
                              info: _workHours!,
                              isAdmin: _isAdminUser,
                              onContact: () => _tabController.animateTo(0),
                              onResume: _workHours!.canResume ? _resumeWork : null,
                              resuming: _isResumingWork,
                            ),
                            const SizedBox(height: 10),
                          ],
                          TicketEditHistoryBanner(histories: _editHistories),
                          TicketStatusTimeline(ticket: _currentTicket),
                          const SizedBox(height: 10),
                          TicketSlaCard(ticket: _currentTicket),
                          _buildEquipmentLoanCard(),
                          _buildBookingActionCard(),
                        ],
                      ),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _StickyTabBarDelegate(
                      TabBar(
                        controller: _tabController,
                        indicatorColor: AppTheme.oceanWater,
                        labelColor: AppTheme.oceanWater,
                        unselectedLabelColor: Colors.grey.shade600,
                        labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
                        tabs: [
                          const Tab(text: 'Chat'),
                          Tab(text: 'Lampiran (${_attachments.length})'),
                          const Tab(text: 'Detail'),
                        ],
                      ),
                    ),
                  ),
                ];
              },
              body: TabBarView(
                controller: _tabController,
                children: [
                  _buildChatTab(),
                  _buildAttachmentTab(),
                  _buildDetailTab(),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _isLoadingDetail ? null : _buildBottomActionArea(context, isKeyboardOpen, canReply),
    );
  }

  Widget _buildDetailTab() {
    final activeFormFields = _formFields.where((field) {
      final val = _formData[field['id'].toString()];
      if (val == null || val.toString().trim().isEmpty) return false;
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      children: [
        // Card 1: Informasi Utama
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF00768C)),
                      SizedBox(width: 6),
                      Text(
                        'INFORMASI UTAMA',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '#${_currentTicket.id}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                _currentTicket.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 14),
              _buildDetailRow(Icons.category_outlined, 'Kategori Layanan', _currentTicket.category),
              const SizedBox(height: 12),
              _buildDetailRow(Icons.person_outline_rounded, 'Nama Pemohon', _currentTicket.requesterName.isNotEmpty ? _currentTicket.requesterName : '-'),
              const SizedBox(height: 12),
              _buildDetailRow(Icons.engineering_outlined, 'Ditugaskan Ke', _currentTicket.assignedTo ?? 'Belum ada teknisi'),
              const SizedBox(height: 12),
              _buildDetailRow(Icons.calendar_today_outlined, 'Waktu Diajukan', formatDateTime(_currentTicket.createdAt, pattern: 'dd MMMM yyyy, HH:mm')),
              if (_isRevisionEnabled || _revisionCount > 0) ...[
                const SizedBox(height: 12),
                _buildDetailRow(
                  Icons.edit_note_rounded,
                  'Kuota Revisi',
                  '$_revisionCount dari $_maxRevisions kali digunakan${_isResultAccepted ? ' (Hasil Diterima)' : ''}',
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Card 2: Rincian Formulir
        if (activeFormFields.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.assignment_outlined, size: 16, color: Color(0xFF00768C)),
                    SizedBox(width: 6),
                    Text(
                      'RINCIAN FORMULIR',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...activeFormFields.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final field = entry.value;
                  final val = _formData[field['id'].toString()]?.toString() ?? '-';
                  final label = field['label']?.toString() ?? 'Field';
                  final isLast = idx == activeFormFields.length - 1;

                  return Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            val,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          )
        else if (_currentTicket.summaryItems.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.assignment_outlined, size: 16, color: Color(0xFF00768C)),
                    SizedBox(width: 6),
                    Text(
                      'RINCIAN FORMULIR',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ..._currentTicket.summaryItems.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (item.key.isNotEmpty)
                            Text(
                              item.key,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            item.value,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),

        // Card 3: Penilaian CSAT
        if (_csatData != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.star_rounded, size: 18, color: Color(0xFFD97706)),
                    SizedBox(width: 6),
                    Text(
                      'PENILAIAN KEPUASAN (CSAT)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ...List.generate(5, (index) {
                      final ratingVal = (_csatData!['rating'] is int ? _csatData!['rating'] : int.tryParse(_csatData!['rating'].toString())) ?? 0;
                      return Icon(
                        index < ratingVal ? Icons.star_rounded : Icons.star_border_rounded,
                        color: const Color(0xFFF59E0B),
                        size: 24,
                      );
                    }),
                    const SizedBox(width: 8),
                    Text(
                      '${_csatData!['rating']}/5',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ],
                ),
                if (_csatData!['comment'] != null && _csatData!['comment'].toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '"${_csatData!['comment']}"',
                    style: const TextStyle(
                      fontStyle: FontStyle.italic,
                      fontSize: 12.5,
                      color: Color(0xFF78350F),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF64748B)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAttachmentTab() {
    if (_attachments.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.attach_file, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text('Belum ada lampiran pada tiket ini', style: TextStyle(color: Colors.grey.shade500)),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _attachments.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final att = _attachments[index];
        String fileName = (att['fileName'] ?? att['original_name'] ?? 'Lampiran').toString();
        final mimeType = att['mimeType']?.toString() ?? att['mime_type']?.toString();
        if (!fileName.contains('.')) {
          final ext = mimeType != null && mimeType.contains('png')
              ? 'png'
              : (mimeType != null && mimeType.contains('pdf') ? 'pdf' : 'jpg');
          fileName = '$fileName.$ext';
        }
        final isImage = AttachmentService.isImage(fileName, mimeType);
        final url = AttachmentService.resolveAttachmentUrl(att);

        return InkWell(
          onTap: () {
            if (url.isNotEmpty) {
              if (isImage) {
                showAuthImagePreview(context, url: url, title: fileName);
              } else {
                AttachmentService.downloadAndOpenFile(context, url: url, fileName: fileName);
              }
            }
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                if (isImage && url.isNotEmpty)
                  AuthAttachmentImage(
                    imageUrl: url,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    borderRadius: BorderRadius.circular(10),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isImage
                          ? Colors.blue.shade50
                          : AttachmentService.fileVisual(fileName, mimeType).bgColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isImage
                          ? Icons.image_rounded
                          : AttachmentService.fileVisual(fileName, mimeType).icon,
                      color: isImage
                          ? Colors.blue
                          : AttachmentService.fileVisual(fileName, mimeType).color,
                      size: 24,
                    ),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fileName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF1E293B)),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        att['fileSize'] != null
                            ? '${(int.tryParse(att['fileSize'].toString()) ?? 0) ~/ 1024} KB'
                            : (mimeType != null && mimeType.isNotEmpty ? mimeType : 'Dokumen'),
                        style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    isImage ? Icons.visibility_rounded : Icons.download_rounded,
                    size: 20,
                    color: const Color(0xFF64748B),
                  ),
                  onPressed: () {
                    if (url.isNotEmpty) {
                      if (isImage) {
                        showAuthImagePreview(context, url: url, title: fileName);
                      } else {
                        AttachmentService.downloadAndOpenFile(context, url: url, fileName: fileName);
                      }
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildChatTab() {
    final isTicketClosed = _currentTicket.status == TicketStatus.solved ||
        _currentTicket.status == TicketStatus.rejected ||
        _currentTicket.status == TicketStatus.cancelled;

    return RefreshIndicator(
      onRefresh: _silentRefreshTicketDetail,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(16)),
              child: const Text('Riwayat Chat', style: TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.w500)),
            ),
          ),
          const SizedBox(height: 16),
          if (_logs.isNotEmpty)
            ...TicketReply.sortChronologically(_logs).map((reply) => ChatBubble(
              reply: reply,
              isCurrentUserAdmin: _isAdminUser,
              requesterName: widget.ticket.requesterName,
              currentAdminId: _currentAdminId,
              currentAdminName: _currentAdminName,
              isTicketClosed: isTicketClosed,
              onEdit: _showEditCommentSheet,
            ))
          else
            Container(
              padding: const EdgeInsets.all(32.0),
              alignment: Alignment.center,
              child: const Text('Belum ada pesan', style: TextStyle(color: Colors.grey)),
            ),
          SizedBox(key: _chatBottomKey, height: 1),
        ],
      ),
    );
  }

  Widget _buildBottomActionArea(BuildContext context, bool isKeyboardOpen, bool canReply) {
    final isSolved = _currentTicket.status == TicketStatus.solved;
    final isClosed = _currentTicket.status == TicketStatus.cancelled ||
        _currentTicket.status == TicketStatus.rejected;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom > 0 ? 16 : (MediaQuery.of(context).padding.bottom + 16),
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAFC).withValues(alpha: 0.95),
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, -4)),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyAttachments.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                height: 60,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _replyAttachments.length,
                  itemBuilder: (ctx, i) {
                    final file = _replyAttachments[i];
                    final visual = AttachmentService.fileVisual(file.name);
                    final isImg = AttachmentService.isImage(file.name);
                    return Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade300)),
                      child: Row(
                        children: [
                          Icon(visual.icon, size: 18, color: visual.color),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 130),
                            child: Text(
                              file.name,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF1E293B), fontWeight: FontWeight.w500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          if (isImg) ...[
                            IconButton(
                              icon: const Icon(Icons.draw_rounded, size: 16, color: AppTheme.oceanWater),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              tooltip: 'Coret & Tandai Foto',
                              onPressed: () async {
                                final annotated = await ImageDoodleScreen.annotate(context, file);
                                if (annotated != null && mounted) {
                                  setState(() {
                                    _replyAttachments[i] = annotated;
                                  });
                                }
                              },
                            ),
                            const SizedBox(width: 4),
                          ],
                          IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => setState(() => _replyAttachments.removeAt(i)),
                          )
                        ],
                      ),
                    );
                  }
                )
              ),
            // Chat input (only if ticket is not closed)
            if (canReply && !isSolved)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.attach_file, color: Colors.grey.shade600),
                      onPressed: () => _showAttachmentOptions(context),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        focusNode: _chatFocusNode,
                        onTap: _scrollToBottom,
                        decoration: const InputDecoration(
                          hintText: 'Ketik pesan...',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.only(right: 4),
                      decoration: const BoxDecoration(color: AppTheme.oceanWater, shape: BoxShape.circle),
                      child: IconButton(
                        icon: _isSending
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.send, color: Colors.white, size: 20),
                        onPressed: _isSending ? null : () {
                          if (_messageController.text.isNotEmpty || _replyAttachments.isNotEmpty) {
                            _sendMessage(_messageController.text);
                          } else {
                            _chatFocusNode.unfocus();
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),

            // Closed ticket message
            if (isClosed)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 8),
                    Text('Tiket sudah ditutup', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                  ],
                ),
              ),

            // Revision quota info & action buttons for Solved tickets
            if (isSolved && _isRevisionEnabled)
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 200),
                crossFadeState: isKeyboardOpen ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                firstChild: const SizedBox(height: 0, width: double.infinity),
                secondChild: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: _isResultAccepted
                            ? AppTheme.success.withValues(alpha: 0.08)
                            : (_revisionCount >= _maxRevisions
                                ? AppTheme.warning.withValues(alpha: 0.1)
                                : const Color(0xFFF3E8FF)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isResultAccepted
                                ? Icons.verified_rounded
                                : (_revisionCount >= _maxRevisions
                                    ? Icons.info_outline_rounded
                                    : Icons.edit_note_rounded),
                            size: 16,
                            color: _isResultAccepted
                                ? AppTheme.success
                                : (_revisionCount >= _maxRevisions
                                    ? const Color(0xFFD97706)
                                    : const Color(0xFF7C3AED)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _isResultAccepted
                                  ? 'Hasil pekerjaan telah diterima'
                                  : (_revisionCount >= _maxRevisions
                                      ? 'Batas revisi tercapai ($_revisionCount/$_maxRevisions). Silakan terima hasil.'
                                      : 'Sisa kuota revisi: ${_maxRevisions - _revisionCount} dari $_maxRevisions'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _isResultAccepted
                                    ? const Color(0xFF15803D)
                                    : (_revisionCount >= _maxRevisions
                                        ? const Color(0xFFB45309)
                                        : const Color(0xFF6D28D9)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!_isResultAccepted) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (_revisionCount < _maxRevisions) ...[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isActionLoading ? null : _requestRevision,
                                icon: const Icon(Icons.edit_note_rounded, size: 18),
                                label: const Text('Minta Revisi', style: TextStyle(fontWeight: FontWeight.bold)),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  side: const BorderSide(color: AppTheme.brilliantBlue, width: 1.5),
                                  foregroundColor: AppTheme.brilliantBlue,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isActionLoading ? null : _acceptResult,
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                              label: const Text('Terima Hasil', style: TextStyle(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                minimumSize: const Size(0, 46),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                backgroundColor: AppTheme.success,
                                foregroundColor: Colors.white,
                                elevation: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

            // CSAT Button (tampil jika bukan mode revisi tertunda, atau hasil sudah diterima / kuota revisi habis)
            if (isSolved && _csatData == null && (!_isRevisionEnabled || _isResultAccepted || _revisionCount >= _maxRevisions))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _showCsatBottomSheet,
                    icon: const Icon(Icons.star_rounded, size: 20),
                    label: const Text('Beri Penilaian (CSAT)', style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: Colors.white,
                      elevation: 0,
                    ),
                  ),
                ),
              ),
            // CSAT Result Card (if already rated)
            if (_csatData != null)
              Container(
                margin: const EdgeInsets.only(top: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFFBEB), Colors.white],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Penilaian Anda', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
                        Row(
                          children: List.generate(5, (index) {
                            final score = _csatData!['rating'] is int ? _csatData!['rating'] : int.tryParse(_csatData!['rating']?.toString() ?? '0') ?? 0;
                            return Icon(
                              index < score ? Icons.star_rounded : Icons.star_border_rounded,
                              color: index < score ? const Color(0xFFF59E0B) : Colors.grey.shade300,
                              size: 18,
                            );
                          }),
                        ),
                      ],
                    ),
                    if (_csatData!['comment'] != null && _csatData!['comment'].toString().trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '"${_csatData!['comment']}"',
                          style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xFF475569), fontSize: 13),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
  Widget _buildEquipmentLoanCard() {
    if (!_currentTicket.isPengembalianAlat) return const SizedBox.shrink();
    if (_currentTicket.status == TicketStatus.rejected ||
        _currentTicket.status == TicketStatus.cancelled) {
      return const SizedBox.shrink();
    }

    if (!_currentTicket.isSudahDikembalikan &&
        _currentTicket.isKendaraan &&
        _currentTicket.isSchedulePast) {
      return const SizedBox.shrink();
    }

    return EquipmentLoanCard(
      ticket: _currentTicket,
      canManage: false,
      canReportReturn: _currentTicket.canLaporKembali,
      onReportReturn: _handleLaporKembaliAlat,
    );
  }

  Widget _buildBookingActionCard() {
    return BookingActionCard(
      ticket: _currentTicket,
      showWithoutActions: true,
      isLoading: _isActionLoading,
      onConfirmBooking: _handleConfirmBooking,
      onFinishEarly: _handleFinishBookingEarly,
    );
  }

  Future<void> _handleConfirmBooking(
    String confirmationType,
    String? catatan,
  ) async {
    setState(() => _isActionLoading = true);
    final res = await _ticketService.confirmBooking(
      _currentTicket.id,
      confirmationType: confirmationType,
      catatan: catatan,
    );
    if (!mounted) return;
    setState(() => _isActionLoading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            res['success'] == true ? AppTheme.success : AppTheme.danger,
        content: Text(
          res['message']?.toString() ??
              (res['success'] == true
                  ? 'Informasi konfirmasi booking berhasil dikirim'
                  : 'Gagal mengirim informasi konfirmasi booking'),
        ),
      ),
    );

    if (res['success'] == true) {
      await _invalidateTicketCaches();
      await _loadTicketDetail();
      _refreshTicketProviders();
      ref.read(monitorProvider.notifier).refresh();
    }
  }

  Future<void> _handleFinishBookingEarly() async {
    final confirmed = await _showConfirmDialog(
      'Selesaikan Ruangan?',
      'Ruangan ${_currentTicket.bookingNamaAset ?? ''} akan ditandai selesai sekarang dan statusnya di Live Monitor langsung kembali Tersedia.',
      confirmText: 'Ya, Selesaikan',
      confirmColor: const Color(0xFF059669),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isActionLoading = true);
    final res = await _ticketService.finishBookingEarly(_currentTicket.id);
    if (!mounted) return;
    setState(() => _isActionLoading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            res['success'] == true ? AppTheme.success : AppTheme.danger,
        content: Text(
          res['message']?.toString() ??
              (res['success'] == true
                  ? 'Pemakaian ruangan berhasil diselesaikan'
                  : 'Gagal menyelesaikan pemakaian ruangan'),
        ),
      ),
    );

    if (res['success'] == true) {
      await _invalidateTicketCaches();
      await _loadTicketDetail();
      _refreshTicketProviders();
      ref.read(monitorProvider.notifier).refresh();
    }
  }

  Future<void> _handleLaporKembaliAlat() async {
    await ReportReturnAssetSheet.show(
      context,
      ticketId: _currentTicket.id,
      borrowerName: _currentTicket.requesterName,
      equipmentText: _currentTicket.alatText,
      scheduleText: _currentTicket.rentangWaktu,
      onConfirm: (catatan, attachments) async {
        final res = await _ticketService.laporKembaliAlat(
          _currentTicket.id,
          catatan: catatan,
          attachments: attachments,
        );
        if (!mounted) return false;
        if (res['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              margin: const EdgeInsets.all(16),
              backgroundColor: const Color(0xFF4F46E5),
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      res['message']?.toString() ??
                          'Laporan pengembalian alat berhasil dikirim',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          );
          await _invalidateTicketCaches();
          _refreshTicketProviders();
          await _loadTicketDetail();
          return true;
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              margin: const EdgeInsets.all(16),
              backgroundColor: AppTheme.danger,
              content: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      res['message']?.toString() ??
                          'Gagal mengirim laporan pengembalian alat',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          );
          return false;
        }
      },
    );
  }
}

class _StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _StickyTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: const Color(0xFFF7FAFC).withValues(alpha: 0.95),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_StickyTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar;
  }
}
