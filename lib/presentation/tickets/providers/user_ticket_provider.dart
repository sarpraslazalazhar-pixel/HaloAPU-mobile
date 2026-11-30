import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';

class UserTicketNotifier extends StateNotifier<AsyncValue<List<TicketModel>>> {
  final TicketService _ticketService = TicketService();
  int _currentPage = 1;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  List<TicketModel> _allTickets = [];
  List<String>? _currentStatuses;
  String? _searchQuery;
  String _currentTab = 'semua'; // 'semua' atau 'peminjaman_fasilitas'
  String _facilityType = 'semua'; // 'semua', 'alat', 'monitor'
  String _facilityStage = 'aktif'; // 'aktif', 'riwayat', 'semua'
  int _facilityActiveCount = 0;

  UserTicketNotifier() : super(const AsyncValue.loading()) {
    _loadInitial();
  }

  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;
  String get currentTab => _currentTab;
  String get facilityType => _facilityType;
  String get facilityStage => _facilityStage;
  int get facilityActiveCount => _facilityActiveCount;

  void setTab(String tab) {
    if (_currentTab == tab) return;
    _currentTab = tab;
    if (_currentTab == 'peminjaman_fasilitas') {
      _currentStatuses = null;
    }
    _loadInitial();
  }

  void setFacilityType(String type) {
    if (_facilityType == type && _currentTab == 'peminjaman_fasilitas') return;
    _facilityType = type;
    _currentTab = 'peminjaman_fasilitas';
    _currentStatuses = null;
    _loadInitial();
  }

  void setFacilityStage(String stage) {
    if (_facilityStage == stage && _currentTab == 'peminjaman_fasilitas') return;
    _facilityStage = stage;
    _currentTab = 'peminjaman_fasilitas';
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

  Future<void> _loadInitial() async {
    _currentPage = 1;
    _allTickets.clear();

    // Stale-while-revalidate: tampilkan cache dulu jika tersedia
    final isFacilityTab = _currentTab == 'peminjaman_fasilitas';
    final activeStatuses = isFacilityTab ? null : _currentStatuses;
    final activeFacilityType = isFacilityTab ? _facilityType : null;
    final activeFacilityStage = isFacilityTab ? _facilityStage : null;
    final cacheKey = CacheService.ticketListKey(
      tab: _currentTab,
      facilityType: activeFacilityType,
      facilityStage: activeFacilityStage,
      status: activeStatuses?.join(','),
      search: _searchQuery,
      page: _currentPage,
    );
    final cached = CacheService.get(cacheKey);
    if (cached != null && cached is List) {
      _allTickets = cached.map((json) => TicketModel.safeFromJson(json)).toList();
      state = AsyncValue.data(_allTickets);
    } else {
      state = const AsyncValue.loading();
    }

    // Fetch data terbaru dari server di background
    final result = await _ticketService.getTickets(
      page: _currentPage,
      statuses: activeStatuses,
      search: _searchQuery,
      tab: _currentTab,
      facilityType: activeFacilityType,
      facilityStage: activeFacilityStage,
    );
    if (result['success']) {
      final List<dynamic> data = result['data'];
      _allTickets = data.map((json) => TicketModel.safeFromJson(json)).toList();

      final meta = result['meta'] is Map
          ? Map<String, dynamic>.from(result['meta'] as Map)
          : const <String, dynamic>{};
      _hasMore = _currentPage < ((meta['last_page'] as num?)?.toInt() ?? 1);
      if (meta.containsKey('facility_active_count')) {
        _facilityActiveCount =
            int.tryParse(meta['facility_active_count'].toString()) ?? 0;
      }

      state = AsyncValue.data(_allTickets);

      // Simpan ke cache (TTL 5 menit)
      await CacheService.put(cacheKey, data, ttlSeconds: 300);
    } else if (result['statusCode'] == 401) {
      _allTickets.clear();
      _hasMore = false;
      state = AsyncValue.error(
        result['message'] ?? 'Sesi Anda telah berakhir. Silakan login kembali.',
        StackTrace.current,
      );
    } else {
      // Jika gagal (non-401) dan belum ada data, coba stale cache
      if (_allTickets.isEmpty) {
        final stale = CacheService.getStale(cacheKey);
        if (stale != null && stale is List) {
          _allTickets = stale.map((json) => TicketModel.safeFromJson(json)).toList();
          state = AsyncValue.data(_allTickets);
        } else {
          state = AsyncValue.error(result['message'], StackTrace.current);
        }
      }
    }
  }

  Future<void> loadMore() async {
    if (_isLoadingMore || !_hasMore || state is! AsyncData) return;
    _isLoadingMore = true;
    _currentPage++;

    final isFacilityTab = _currentTab == 'peminjaman_fasilitas';
    final activeStatuses = isFacilityTab ? null : _currentStatuses;
    final activeFacilityType = isFacilityTab ? _facilityType : null;
    final activeFacilityStage = isFacilityTab ? _facilityStage : null;

    final result = await _ticketService.getTickets(
      page: _currentPage,
      statuses: activeStatuses,
      search: _searchQuery,
      tab: _currentTab,
      facilityType: activeFacilityType,
      facilityStage: activeFacilityStage,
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
          facilityType: activeFacilityType,
          facilityStage: activeFacilityStage,
          status: activeStatuses?.join(','),
          search: _searchQuery,
          page: _currentPage,
        ),
        data,
        ttlSeconds: 300,
      );
    }

    _isLoadingMore = false;
  }

  Future<void> refresh() => _loadInitial();

  Future<Map<String, dynamic>> laporKembaliAlat(
    String ticketId, {
    String? catatan,
    List<XFile>? attachments,
  }) async {
    final res = await _ticketService.laporKembaliAlat(
      ticketId,
      catatan: catatan,
      attachments: attachments,
    );
    if (res['success'] == true) {
      await CacheService.removeByPrefix('ticket_');
      await _loadInitial();
    }
    return res;
  }

  Future<Map<String, dynamic>> finishBookingEarly(
    String ticketId, {
    String? catatan,
  }) async {
    final res = await _ticketService.finishBookingEarly(
      ticketId,
      catatan: catatan,
    );
    if (res['success'] == true) {
      await CacheService.removeByPrefix('ticket_');
      await _loadInitial();
    }
    return res;
  }

  void addTicket(TicketModel newTicket) {
    if (state is AsyncData) {
      final currentList = state.value!;
      final newList = [newTicket, ...currentList];
      _allTickets = newList;
      state = AsyncValue.data(newList);
    }
  }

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

final userTicketProvider = StateNotifierProvider<UserTicketNotifier, AsyncValue<List<TicketModel>>>((ref) {
  return UserTicketNotifier();
});
