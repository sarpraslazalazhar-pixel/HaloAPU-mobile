import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/services/session_manager.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/monitor_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/app_error_view.dart';
import 'package:halo_apu_mobile/presentation/widgets/offline_banner.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import '../widgets/custom_bottom_nav.dart';
import 'providers/admin_ticket_provider.dart';
import 'widgets/handover_asset_sheet.dart';
import 'widgets/pending_ticket_queue_section.dart';
import 'widgets/report_return_asset_sheet.dart';
import 'widgets/return_asset_sheet.dart';
import 'widgets/ticket_card.dart';
import '../widgets/pagination_footer.dart';
import 'dart:async';

class AdminTicketListScreen extends ConsumerStatefulWidget {
  final String? initialFilter;
  final String? initialTab;

  const AdminTicketListScreen({super.key, this.initialFilter, this.initialTab});

  @override
  ConsumerState<AdminTicketListScreen> createState() => _AdminTicketListScreenState();
}

class _AdminTicketListScreenState extends ConsumerState<AdminTicketListScreen> {
  final ScrollController _scrollController = ScrollController();
  String _activeTab = 'masuk';
  String _selectedFilter = 'Semua';
  final List<String> _filters = ['Semua', 'Aktif', 'Terbuka', 'Diproses', 'Perlu Revisi', 'Tertunda', 'Selesai', 'Ditolak'];
  static const List<({String key, String label})> _loanStageFilters = [
    (key: 'aktif', label: 'Perlu Tindakan'),
    (key: 'menunggu_konfirmasi', label: 'Dilaporkan Kembali'),
    (key: 'menunggu_diserahkan', label: 'Menunggu Dikasih'),
    (key: 'sedang_dipinjam', label: 'Sedang Dipinjam'),
    (key: 'dikembalikan', label: 'Sudah Dikembalikan'),
    (key: 'semua', label: 'Semua'),
  ];
  final TicketService _ticketService = TicketService();
  bool _isLoadingMore = false;
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.initialTab != null &&
        (widget.initialTab == 'masuk' ||
            widget.initialTab == 'saya_ajukan' ||
            widget.initialTab == 'peminjaman_alat')) {
      _activeTab = widget.initialTab!;
    }
    final filter = widget.initialFilter == 'Menunggu' ? 'Terbuka' : widget.initialFilter;
    if (filter != null && _filters.contains(filter)) {
      _selectedFilter = filter;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (widget.initialTab != null) {
          ref.read(adminTicketProvider.notifier).setTab(_activeTab);
        }
        if (filter != null) {
          ref.read(adminTicketProvider.notifier).setFilter(filter);
        }
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _onScroll() async {
    final notifier = ref.read(adminTicketProvider.notifier);
    if (_isLoadingMore || !notifier.hasMore) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      setState(() => _isLoadingMore = true);
      await notifier.loadMore();
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _performSearch(String query) {
    ref.read(adminTicketProvider.notifier).setSearchQuery(query.trim());
  }

  List<TicketModel> _getFilteredTickets(List<TicketModel> tickets) {
    return tickets;
  }

  Future<void> _handleQuickHandover(TicketModel ticket) async {
    await HandoverAssetSheet.show(
      context,
      ticketId: ticket.id,
      borrowerName: ticket.requesterName,
      equipmentText: ticket.alatText,
      scheduleText: ticket.rentangWaktu,
      onConfirm: (penerimaUserId, kondisi, catatan, attachments) async {
        final res = await _ticketService.serahkanAlat(
          ticket.id,
          penerimaUserId: penerimaUserId,
          kondisi: kondisi,
          catatan: catatan,
          attachments: attachments,
        );
        if (!mounted) return false;
        if (res['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.success,
              content: Text(
                res['message']?.toString() ??
                    'Alat berhasil ditandai sudah diserahkan',
              ),
            ),
          );
          await CacheService.removeByPrefix('ticket_');
          ref.read(adminTicketProvider.notifier).refresh();
          ref.read(monitorProvider.notifier).refresh();
          return true;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppTheme.danger,
            content: Text(
              res['message']?.toString() ?? 'Gagal menandai serah-terima alat',
            ),
          ),
        );
        return false;
      },
    );
  }

  Future<void> _handleQuickReturn(TicketModel ticket) async {
    await ReturnAssetSheet.show(
      context,
      ticketId: ticket.id,
      hasHandedOver: ticket.isSudahDiserahkan,
      borrowerName: ticket.requesterName,
      equipmentText: ticket.alatText,
      scheduleText: ticket.rentangWaktu,
      onConfirm: (kondisi, catatan, attachments) async {
        final res = await _ticketService.kembalikanAlat(
          ticket.id,
          kondisi: kondisi,
          catatan: catatan,
          attachments: attachments,
        );
        if (!mounted) return false;
        if (res['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.success,
              content: Text(
                res['message']?.toString() ?? 'Alat berhasil dikembalikan',
              ),
            ),
          );
          await CacheService.removeByPrefix('ticket_');
          ref.read(adminTicketProvider.notifier).refresh();
          ref.read(monitorProvider.notifier).refresh();
          return true;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppTheme.danger,
            content: Text(
              res['message']?.toString() ??
                  'Gagal menandai pengembalian alat',
            ),
          ),
        );
        return false;
      },
    );
  }

  Future<void> _handleQuickReportReturn(TicketModel ticket) async {
    await ReportReturnAssetSheet.show(
      context,
      ticketId: ticket.id,
      borrowerName: ticket.requesterName,
      equipmentText: ticket.alatText,
      scheduleText: ticket.rentangWaktu,
      onConfirm: (catatan, attachments) async {
        final res = await _ticketService.laporKembaliAlat(
          ticket.id,
          catatan: catatan,
          attachments: attachments,
        );
        if (!mounted) return false;
        if (res['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: const Color(0xFF4F46E5),
              content: Text(
                res['message']?.toString() ??
                    'Laporan pengembalian alat berhasil dikirim',
              ),
            ),
          );
          await CacheService.removeByPrefix('ticket_');
          ref.read(adminTicketProvider.notifier).refresh();
          ref.read(monitorProvider.notifier).refresh();
          return true;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppTheme.danger,
            content: Text(
              res['message']?.toString() ??
                  'Gagal mengirim laporan pengembalian alat',
            ),
          ),
        );
        return false;
      },
    );
  }

  Future<void> _handleQuickFinishBooking(TicketModel ticket) async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Selesaikan Ruangan?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ruangan ${ticket.bookingNamaAset ?? ''} akan ditandai selesai sekarang dan statusnya di Live Monitor langsung kembali Tersedia.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Catatan (Opsional)',
                hintText: 'Misal: Rapat selesai lebih cepat',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, Selesaikan'),
          ),
        ],
      ),
    );
    final note = noteController.text.trim();
    noteController.dispose();

    if (confirmed != true || !mounted) return;

    final res = await _ticketService.finishBookingEarly(
      ticket.id,
      catatan: note.isEmpty ? null : note,
    );
    if (!mounted) return;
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
      await CacheService.removeByPrefix('ticket_');
      ref.read(adminTicketProvider.notifier).refresh();
      ref.read(monitorProvider.notifier).refresh();
    }
  }

  Widget _buildTabButton({
    required String tabKey,
    required String activeTab,
    required IconData icon,
    required String label,
    int? badgeCount,
  }) {
    final isSelected = activeTab == tabKey;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (activeTab == tabKey) return;
          setState(() {
            _activeTab = tabKey;
            _selectedFilter = 'Semua';
          });
          ref.read(adminTicketProvider.notifier).setTab(tabKey);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF00768C) : Colors.transparent,
            borderRadius: BorderRadius.circular(25),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? Colors.white : Colors.grey.shade700,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.grey.shade700,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              if (badgeCount != null && badgeCount > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.25)
                        : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.white : const Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(connectivityProvider, (prev, next) {
      if (prev == false && next == true) {
        ref.read(adminTicketProvider.notifier).refresh();
      }
    });
    final ticketState = ref.watch(adminTicketProvider);
    final notifier = ref.read(adminTicketProvider.notifier);
    final canViewLoans = notifier.canViewEquipmentLoans;
    final isLoanManager = notifier.isEquipmentLoanManager;
    final isPersonalFacilityTab = notifier.isPersonalFacilityTab;
    final myPendingReturnCount = notifier.myPendingReturnCount;
    final effectiveTab = (!canViewLoans && _activeTab == 'peminjaman_alat')
        ? 'masuk'
        : _activeTab;
    final isLoanTab = effectiveTab == 'peminjaman_alat';

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text('Manajemen Tiket', style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      ),
      body: Column(
        children: [
          OfflineBanner(
            onRetry: () => ref.read(adminTicketProvider.notifier).refresh(),
          ),
          // Tab Switcher: Antrean Unit vs Tiket Saya (+ Pinjam Alat bila berhak)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Row(
                children: [
                  _buildTabButton(
                    tabKey: 'masuk',
                    activeTab: effectiveTab,
                    icon: Icons.inbox_rounded,
                    label: 'Antrean Unit',
                  ),
                  _buildTabButton(
                    tabKey: 'saya_ajukan',
                    activeTab: effectiveTab,
                    icon: Icons.send_rounded,
                    label: 'Tiket Saya',
                  ),
                  if (canViewLoans)
                    _buildTabButton(
                      tabKey: 'peminjaman_alat',
                      activeTab: effectiveTab,
                      icon: Icons.inventory_2_outlined,
                      label: isPersonalFacilityTab
                          ? 'Pinjam & Fasilitas'
                          : 'Pinjam Alat',
                      badgeCount: notifier.peminjamanAlatCount,
                    ),
                ],
              ),
            ),
          ),
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (val) => _performSearch(val),
              onChanged: (_) {
                setState(() {}); // Hanya update UI untuk ikon clear
              },
              decoration: InputDecoration(
                hintText: 'Cari ID, Layanan, Kanal, atau Detail...',
                prefixIcon: IconButton(
                  icon: const Icon(Icons.search, color: Colors.grey),
                  onPressed: () => _performSearch(_searchController.text),
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                          _performSearch('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          // Filter Chips (Status biasa atau 5 sub-filter Pinjam Alat)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: isLoanTab
                ? Row(
                    children: _loanStageFilters.map((stage) {
                      final isSelected = notifier.loanStage == stage.key;
                      final stageCount = notifier.loanStageCounts[stage.key];
                      final stageTitle = isPersonalFacilityTab
                          ? (stage.key == 'aktif'
                              ? 'Aktif'
                              : (stage.key == 'dikembalikan'
                                  ? 'Selesai / Kembali'
                                  : stage.label))
                          : stage.label;
                      final label = stageCount != null
                          ? '$stageTitle ($stageCount)'
                          : stageTitle;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(label),
                          selected: isSelected,
                          onSelected: (_) {
                            notifier.setLoanStage(stage.key);
                          },
                          backgroundColor: Colors.grey.shade100,
                          selectedColor:
                              const Color(0xFF00B8D9).withValues(alpha: 0.2),
                          checkmarkColor: const Color(0xFF00B8D9),
                          labelStyle: TextStyle(
                            color: isSelected
                                ? const Color(0xFF0066FF)
                                : Colors.grey.shade700,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: isSelected
                                  ? const Color(0xFF00B8D9)
                                  : Colors.transparent,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  )
                : Row(
                    children: _filters.map((filter) {
                      final isSelected = _selectedFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(filter),
                          selected: isSelected,
                          onSelected: (selected) {
                            setState(() {
                              _selectedFilter = filter;
                            });
                            ref.read(adminTicketProvider.notifier).setFilter(filter);
                          },
                          backgroundColor: Colors.grey.shade100,
                          selectedColor: const Color(0xFF00B8D9).withValues(alpha: 0.2),
                          checkmarkColor: const Color(0xFF00B8D9),
                          labelStyle: TextStyle(
                            color: isSelected ? const Color(0xFF0066FF) : Colors.grey.shade700,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: isSelected ? const Color(0xFF00B8D9) : Colors.transparent,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),

          if (isLoanTab && isLoanManager && myPendingReturnCount > 0)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      size: 18, color: Color(0xFFB45309)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Anda memiliki $myPendingReturnCount alat pinjaman pribadi yang perlu dikembalikan.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (isLoanTab && !isLoanManager)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.inventory_2_outlined,
                      size: 16, color: Color(0xFF1D4ED8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isPersonalFacilityTab
                          ? 'Menampilkan alat yang Anda pinjam serta peminjaman ruangan/kendaraan (Live Monitor) yang Anda ajukan'
                          : 'Menampilkan alat yang Anda pinjam',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E40AF),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Ticket List
          Expanded(
            child: ticketState.when(
              loading: () => const TicketListSkeleton(count: 4, showHeader: false),
              error: (error, stack) {
                final showOfflineQueue = effectiveTab == 'saya_ajukan' &&
                    ref.watch(pendingTicketsProvider).isNotEmpty;
                return Column(
                  children: [
                    if (showOfflineQueue)
                      const PendingTicketQueueSection(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                      ),
                    Expanded(
                      child: AppErrorView(
                        error: error,
                        fullPage: false,
                        onRetry: () => ref.read(adminTicketProvider.notifier).refresh(),
                        onLogin: () => SessionManager.instance.forceReLogin(),
                      ),
                    ),
                  ],
                );
              },
              data: (tickets) {
                final filteredTickets = _getFilteredTickets(tickets);
                final hasMore = ref.read(adminTicketProvider.notifier).hasMore;
                final showOfflineQueue = effectiveTab == 'saya_ajukan' &&
                    ref.watch(pendingTicketsProvider).isNotEmpty;

                if (filteredTickets.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () => ref.read(adminTicketProvider.notifier).refresh(),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(
                        bottom: bottomNavScrollClearance(context),
                      ),
                      children: [
                        if (showOfflineQueue)
                          const PendingTicketQueueSection(
                            padding: EdgeInsets.fromLTRB(16, 12, 16, 16),
                          ),
                        SizedBox(
                          height: MediaQuery.of(context).size.height *
                              (showOfflineQueue ? 0.28 : 0.5),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.inbox_outlined,
                                    size: showOfflineQueue ? 48 : 64,
                                    color: Colors.grey.shade400),
                                const SizedBox(height: 12),
                                Text(
                                  showOfflineQueue
                                      ? 'Belum ada tiket terkirim di server'
                                      : (effectiveTab == 'saya_ajukan'
                                          ? 'Belum ada tiket yang Anda ajukan'
                                          : (isLoanTab
                                              ? (isPersonalFacilityTab
                                                  ? 'Belum ada peminjaman alat atau fasilitas'
                                                  : 'Belum ada tiket peminjaman alat pada tahap ini')
                                              : 'Belum ada tiket di unit ini')),
                                  style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: showOfflineQueue ? 14 : 16),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final extraQueueHeader = showOfflineQueue ? 1 : 0;
                return RefreshIndicator(
                  onRefresh: () => ref.read(adminTicketProvider.notifier).refresh(),
                  color: const Color(0xFF00B8D9),
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      bottomNavScrollClearance(context),
                    ),
                    itemCount: filteredTickets.length + extraQueueHeader + 1,
                    itemBuilder: (context, index) {
                      if (showOfflineQueue && index == 0) {
                        return const PendingTicketQueueSection(
                          padding: EdgeInsets.only(bottom: 12),
                        );
                      }
                      final ticketIndex = index - extraQueueHeader;
                      if (ticketIndex == filteredTickets.length) {
                        return PaginationFooter(
                          isLoading: _isLoadingMore,
                          hasMore: hasMore,
                        );
                      }
                      final ticket = filteredTickets[ticketIndex];
                      final isLoanItem = ticket.isEquipmentLoan;
                      final showLoanDetails = isLoanTab && isLoanItem;
                      final showFacilityDetails = ticket.hasBooking &&
                          (!isLoanItem || ticket.canFinishBookingEarly);
                      return TicketCard(
                        ticket: ticket,
                        showLoanDetails: showLoanDetails,
                        showFacilityDetails: showFacilityDetails,
                        showPersonalLoanBadge: isLoanTab && isLoanItem,
                        onQuickHandover: showLoanDetails && ticket.canSerahkan
                            ? () => _handleQuickHandover(ticket)
                            : null,
                        onQuickReturn: showLoanDetails && ticket.canKembalikan
                            ? () => _handleQuickReturn(ticket)
                            : null,
                        onQuickReportReturn: showLoanDetails &&
                                ticket.canLaporKembali &&
                                ticket.isSudahDiserahkan
                            ? () => _handleQuickReportReturn(ticket)
                            : null,
                        onQuickFinishBooking: ticket.canFinishBookingEarly
                            ? () => _handleQuickFinishBooking(ticket)
                            : null,
                        onTap: () {
                          if (effectiveTab == 'saya_ajukan' ||
                              (isLoanTab && isPersonalFacilityTab)) {
                            context.push('/tickets/user/detail', extra: ticket);
                          } else {
                            context.push('/tickets/admin/detail', extra: ticket);
                          }
                        },
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      extendBody: true,
      bottomNavigationBar: const AdminBottomNav(currentIndex: 1), // Index 1 is Antrean
      floatingActionButton: CustomFloatingActionButton(
        icon: Icons.add,
        onPressed: () => context.push('/tickets/create'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }
}
