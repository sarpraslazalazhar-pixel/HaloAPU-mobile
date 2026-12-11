import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/utils/ticket_offline_filter.dart';

class AdminTicketNotifier extends StateNotifier<AsyncValue<List<TicketModel>>> {
  final TicketService _ticketService = TicketService();
  int _currentPage = 1;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  List<TicketModel> _allTickets = [];
  List<String>? _currentStatuses;
  String? _searchQuery;
  String _currentTab = 'masuk'; // 'masuk', 'saya_ajukan', atau 'peminjaman_alat'
  bool _canViewEquipmentLoans = true;
  bool _isEquipmentLoanManager = false;
  bool _isPersonalFacilityTab = false;
  int _peminjamanAlatCount = 0;
  int _myPendingReturnCount = 0;
  String _loanStage = 'aktif';
  Map<String, int> _loanStageCounts = const {};

  AdminTicketNotifier() : super(const AsyncValue.loading()) {
    _loadInitial();
  }

  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;
  String get currentTab => _currentTab;
  bool get canViewEquipmentLoans => _canViewEquipmentLoans;
  bool get isEquipmentLoanManager => _isEquipmentLoanManager;
  bool get isPersonalFacilityTab => _isPersonalFacilityTab;
  int get peminjamanAlatCount => _peminjamanAlatCount;
  int get myPendingReturnCount => _myPendingReturnCount;
  String get loanStage => _loanStage;
  Map<String, int> get loanStageCounts => _loanStageCounts;

  void setTab(String tab) {
    if (_currentTab == tab) return;
    _currentTab = tab;
    _currentStatuses = null;
    _loadInitial();
  }

  void setLoanStage(String stage) {
    if (_loanStage == stage && _currentTab == 'peminjaman_alat') return;
    _loanStage = stage;
    _currentTab = 'peminjaman_alat';
    _currentStatuses = null;
    _loadInitial();
  }
  void setFilter(String filter) {
    switch (filter) {
      case 'Semua':
        _currentStatuses = null;
        break;
      case 'Aktif':
        _currentStatuses = ['open', 'on_proses', 'pending', 'need_revision'];
        break;
      case 'Terbuka':
      case 'Menunggu':
        _currentStatuses = ['open'];
        break;
      case 'Diproses':
        _currentStatuses = ['on_proses'];
        break;
      case 'Perlu Revisi':
        _currentStatuses = ['need_revision'];
        break;
      case 'Tertunda':
        _currentStatuses = ['pending'];
        break;
      case 'Selesai':
        _currentStatuses = ['solve'];
        break;
      case 'Ditolak':
        _currentStatuses = ['reject', 'dibatalkan'];
        break;
      default:
        _currentStatuses = null;
    }
    _loadInitial();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _loadInitial();
  }

  List<TicketModel>? _loadStaleTickets({
    required String cacheKey,
    required String? activeLoanStage,
  }) {
    final direct = CacheService.getStale(cacheKey);
    if (direct is List) {
      return direct.map((json) => TicketModel.safeFromJson(json)).toList();
    }

    final hasFilterOrSearch =
        (_currentStatuses != null && _currentStatuses!.isNotEmpty) ||
        (_searchQuery != null && _searchQuery!.trim().isNotEmpty);
    if (!hasFilterOrSearch) return null;

    final masterKey = CacheService.ticketListKey(
      tab: _currentTab,
      loanStage: activeLoanStage,
      status: null,
      search: null,
      page: 1,
    );
    final masterRaw = CacheService.getStale(masterKey);
    if (masterRaw is! List) return null;

    final masterTickets =
        masterRaw.map((json) => TicketModel.safeFromJson(json)).toList();
    return filterTicketsLocally(
      masterTickets,
      statuses: _currentTab == 'peminjaman_alat' ? null : _currentStatuses,
      searchQuery: _searchQuery,
    );
  }

  Future<void> _loadInitial({bool forceRefresh = false}) async {
    _currentPage = 1;
    _allTickets.clear();

    // Stale-while-revalidate: tampilkan cache segera (0ms), lalu segarkan di background
    final activeLoanStage = _currentTab == 'peminjaman_alat' ? _loanStage : null;
    final cacheKey = CacheService.ticketListKey(
      tab: _currentTab,
      loanStage: activeLoanStage,
      status: _currentStatuses?.join(','),
      search: _searchQuery,
      page: _currentPage,
    );
    final preloaded = _loadStaleTickets(
      cacheKey: cacheKey,
      activeLoanStage: activeLoanStage,
    );
    if (preloaded != null) {
      _allTickets = preloaded;
      state = AsyncValue.data(_allTickets);
    } else if (!state.hasValue) {
      state = const AsyncValue.loading();
    }

    // Fetch data terbaru dari server di background
    final result = await _ticketService.getTickets(
      page: _currentPage,
      statuses: _currentTab == 'peminjaman_alat' ? null : _currentStatuses,
      search: _searchQuery,
      tab: _currentTab,
      loanStage: activeLoanStage,
    );
    if (!mounted) return;

    if (result['success'] == true) {
      final List<dynamic> data = result['data'];
      _allTickets = data.map((json) => TicketModel.safeFromJson(json)).toList();

      final meta = result['meta'] is Map
          ? Map<String, dynamic>.from(result['meta'] as Map)
          : const <String, dynamic>{};
      _hasMore = _currentPage < ((meta['last_page'] as num?)?.toInt() ?? 1);
      if (meta.containsKey('can_view_equipment_loans')) {
        _canViewEquipmentLoans = meta['can_view_equipment_loans'] == true;
      }
      if (meta.containsKey('is_equipment_loan_manager')) {
        _isEquipmentLoanManager = meta['is_equipment_loan_manager'] == true;
      }
      if (meta.containsKey('is_personal_facility_tab')) {
        _isPersonalFacilityTab = meta['is_personal_facility_tab'] == true;
      }
      if (meta.containsKey('peminjaman_alat_count')) {
        _peminjamanAlatCount =
            int.tryParse(meta['peminjaman_alat_count'].toString()) ?? 0;
      }
      if (meta.containsKey('my_pending_return_count')) {
        _myPendingReturnCount =
            int.tryParse(meta['my_pending_return_count'].toString()) ?? 0;
      }
      if (meta['current_tab'] is String &&
          (meta['current_tab'] as String).isNotEmpty) {
        _currentTab = meta['current_tab'] as String;
      }
      if (meta['loan_stage'] is String &&
          (meta['loan_stage'] as String).isNotEmpty) {
        _loanStage = meta['loan_stage'] as String;
      }
      if (meta['loan_stage_counts'] is Map) {
        final rawCounts = Map<String, dynamic>.from(meta['loan_stage_counts'] as Map);
        _loanStageCounts = rawCounts.map(
          (k, v) => MapEntry(k, int.tryParse(v.toString()) ?? 0),
        );
      }

      state = AsyncValue.data(_allTickets);

      // Simpan ke cache (TTL segar 5 menit, retensi fallback offline 7 hari)
      await CacheService.put(cacheKey, data, ttlSeconds: 300);
    } else if (result['statusCode'] == 401) {
      _allTickets.clear();
      _hasMore = false;
      state = AsyncValue.error(
        result['message'] ?? 'Sesi Anda telah berakhir. Silakan login kembali.',
        StackTrace.current,
      );
    } else if (_allTickets.isEmpty) {
      state = AsyncValue.error(
        result['message'] ?? 'Gagal memuat daftar tiket.',
        StackTrace.current,
      );
    }
  }

  Future<void> loadMore() async {
    if (_isLoadingMore || !_hasMore || state is! AsyncData) return;
    _isLoadingMore = true;
    _currentPage++;

    final activeLoanStage = _currentTab == 'peminjaman_alat' ? _loanStage : null;
    final result = await _ticketService.getTickets(
      page: _currentPage,
      statuses: _currentTab == 'peminjaman_alat' ? null : _currentStatuses,
      search: _searchQuery,
      tab: _currentTab,
      loanStage: activeLoanStage,
    );
    if (result['success']) {
      final List<dynamic> data = result['data'];
      final newTickets = data.map((json) => TicketModel.safeFromJson(json)).toList();
      _allTickets.addAll(newTickets);
      
      final meta = result['meta'];
      _hasMore = _currentPage < (meta['last_page'] ?? 1);
      
      state = AsyncValue.data(_allTickets);

      // Simpan ke cache (TTL 5 menit)
      await CacheService.put(
        CacheService.ticketListKey(
          tab: _currentTab,
          loanStage: activeLoanStage,
          status: _currentStatuses?.join(','),
          search: _searchQuery,
          page: _currentPage,
        ),
        data,
        ttlSeconds: 300,
      );
    } else {
      _currentPage--;
    }

    _isLoadingMore = false;
  }

  Future<void> refresh() => _loadInitial(forceRefresh: true);

  void updateTicket(TicketModel updatedTicket) {
    if (state is AsyncData) {
      final currentList = state.value!;
      final index = currentList.indexWhere((t) => t.id == updatedTicket.id);
      if (index != -1) {
        final newList = List<TicketModel>.from(currentList);
        newList[index] = updatedTicket;
        _allTickets = newList;
        state = AsyncValue.data(newList);
      }
    }
  }
}

final adminTicketProvider = StateNotifierProvider<AdminTicketNotifier, AsyncValue<List<TicketModel>>>((ref) {
  return AdminTicketNotifier();
});
