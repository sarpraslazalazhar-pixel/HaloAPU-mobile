import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/session_manager.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/monitor_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/app_error_view.dart';
import 'package:halo_apu_mobile/presentation/widgets/offline_banner.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';
import '../widgets/custom_bottom_nav.dart';
import '../widgets/pagination_footer.dart';
import 'providers/user_ticket_provider.dart';
import 'widgets/pending_ticket_queue_section.dart';
import 'widgets/report_return_asset_sheet.dart';
import 'widgets/ticket_card.dart';

class UserTicketListScreen extends ConsumerStatefulWidget {
  final String? initialFilter;

  const UserTicketListScreen({super.key, this.initialFilter});

  @override
  ConsumerState<UserTicketListScreen> createState() =>
      _UserTicketListScreenState();
}

class _UserTicketListScreenState extends ConsumerState<UserTicketListScreen> {
  final ScrollController _scrollController = ScrollController();
  String _selectedFilter = 'Semua';
  final List<String> _filters = [
    'Semua',
    'Aktif',
    'Menunggu',
    'Diproses',
    'Perlu Revisi',
    'Tertunda',
    'Selesai',
    'Ditolak',
  ];
  static const List<({String key, String label})> _facilityTypes = [
    (key: 'semua', label: 'Semua'),
    (key: 'alat', label: 'Pinjam Alat'),
    (key: 'monitor', label: 'Ruangan & Kendaraan'),
  ];
  static const List<({String key, String label})> _facilityStages = [
    (key: 'aktif', label: 'Aktif'),
    (key: 'riwayat', label: 'Riwayat'),
    (key: 'semua', label: 'Semua'),
  ];
  bool _isLoadingMore = false;
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.initialFilter != null && _filters.contains(widget.initialFilter)) {
      _selectedFilter = widget.initialFilter!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(userTicketProvider.notifier).setFilter(widget.initialFilter!);
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _onScroll() async {
    final notifier = ref.read(userTicketProvider.notifier);
    if (_isLoadingMore || !notifier.hasMore) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      setState(() => _isLoadingMore = true);
      await notifier.loadMore();
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _performSearch(String query) {
    ref.read(userTicketProvider.notifier).setSearchQuery(query.trim());
  }

  List<TicketModel> _getFilteredTickets(List<TicketModel> tickets) {
    return tickets;
  }

  Future<void> _handleQuickReportReturn(TicketModel ticket) async {
    await ReportReturnAssetSheet.show(
      context,
      ticketId: ticket.id,
      borrowerName: ticket.requesterName,
      equipmentText: ticket.alatText,
      scheduleText: ticket.rentangWaktu,
      onConfirm: (catatan, attachments) async {
        final res = await ref.read(userTicketProvider.notifier).laporKembaliAlat(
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

  Future<void> _handleQuickFinishRoom(TicketModel ticket) async {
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
              'Ruangan ${ticket.bookingNamaAset ?? ''} akan ditandai selesai sekarang dan kembali Tersedia di Live Monitor.',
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

    final res = await ref.read(userTicketProvider.notifier).finishBookingEarly(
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
            if (tabKey == 'peminjaman_fasilitas') {
              _selectedFilter = 'Semua';
            }
          });
          ref.read(userTicketProvider.notifier).setTab(tabKey);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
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
              const SizedBox(width: 5),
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
                const SizedBox(width: 5),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.25)
                        : const Color(0xFFE0E7FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color:
                          isSelected ? Colors.white : const Color(0xFF4338CA),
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
        ref.read(userTicketProvider.notifier).refresh();
      }
    });
    final ticketState = ref.watch(userTicketProvider);
    final pendingQueue = ref.watch(pendingTicketsProvider);
    final notifier = ref.read(userTicketProvider.notifier);
    final isFacilityTab = notifier.currentTab == 'peminjaman_fasilitas';
    final showOfflineQueue = !isFacilityTab && pendingQueue.isNotEmpty;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text('Tiket Saya',
            style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
      ),
      body: Column(
        children: [
          OfflineBanner(
            onRetry: () => ref.read(userTicketProvider.notifier).refresh(),
          ),

          // Tab Switcher: Semua Tiket vs Peminjaman & Fasilitas
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Row(
                children: [
                  _buildTabButton(
                    tabKey: 'semua',
                    activeTab: notifier.currentTab,
                    icon: Icons.receipt_long_rounded,
                    label: 'Semua Tiket',
                  ),
                  _buildTabButton(
                    tabKey: 'peminjaman_fasilitas',
                    activeTab: notifier.currentTab,
                    icon: Icons.inventory_2_outlined,
                    label: 'Pinjam & Fasilitas',
                    badgeCount: notifier.facilityActiveCount,
                  ),
                ],
              ),
            ),
          ),

          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (val) => _performSearch(val),
              onChanged: (_) {
                setState(() {});
              },
              decoration: InputDecoration(
                hintText: isFacilityTab
                    ? 'Cari ID, Alat, Ruangan, Kendaraan...'
                    : 'Cari ID, Layanan, Kanal, atau Detail...',
                prefixIcon: IconButton(
                  icon: const Icon(Icons.search, color: Colors.grey),
                  onPressed: () => _performSearch(_searchController.text),
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear,
                            size: 18, color: Colors.grey),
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

          // Filter Chips
          if (isFacilityTab) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: _facilityTypes.map((typeItem) {
                  final isSelected = notifier.facilityType == typeItem.key;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(typeItem.label),
                      selected: isSelected,
                      onSelected: (_) {
                        setState(() {});
                        notifier.setFacilityType(typeItem.key);
                      },
                      backgroundColor: Colors.grey.shade100,
                      selectedColor:
                          const Color(0xFF4F46E5).withValues(alpha: 0.16),
                      checkmarkColor: const Color(0xFF4F46E5),
                      labelStyle: TextStyle(
                        color: isSelected
                            ? const Color(0xFF4338CA)
                            : Colors.grey.shade700,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isSelected
                              ? const Color(0xFF4F46E5)
                              : Colors.transparent,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Row(
                children: _facilityStages.map((stageItem) {
                  final isSelected = notifier.facilityStage == stageItem.key;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(stageItem.label),
                      selected: isSelected,
                      onSelected: (_) {
                        setState(() {});
                        notifier.setFacilityStage(stageItem.key);
                      },
                      backgroundColor: Colors.grey.shade100,
                      selectedColor:
                          const Color(0xFF00B8D9).withValues(alpha: 0.2),
                      checkmarkColor: const Color(0xFF00B8D9),
                      labelStyle: TextStyle(
                        color: isSelected
                            ? const Color(0xFF0066FF)
                            : Colors.grey.shade700,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 12,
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
              ),
            ),
          ] else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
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
                        ref.read(userTicketProvider.notifier).setFilter(filter);
                      },
                      backgroundColor: Colors.grey.shade100,
                      selectedColor:
                          const Color(0xFF00B8D9).withValues(alpha: 0.2),
                      checkmarkColor: const Color(0xFF00B8D9),
                      labelStyle: TextStyle(
                        color: isSelected
                            ? const Color(0xFF0066FF)
                            : Colors.grey.shade700,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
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
              ),
            ),

          // Ticket List
          Expanded(
            child: ticketState.when(
              loading: () =>
                  const TicketListSkeleton(count: 4, showHeader: false),
              error: (error, stack) => Column(
                children: [
                  if (showOfflineQueue)
                    const PendingTicketQueueSection(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                    ),
                  Expanded(
                    child: AppErrorView(
                      error: error,
                      fullPage: false,
                      onRetry: () =>
                          ref.read(userTicketProvider.notifier).refresh(),
                      onLogin: () => SessionManager.instance.forceReLogin(),
                    ),
                  ),
                ],
              ),
              data: (tickets) {
                final filteredTickets = _getFilteredTickets(tickets);
                final hasMore = ref.read(userTicketProvider.notifier).hasMore;

                if (filteredTickets.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () =>
                        ref.read(userTicketProvider.notifier).refresh(),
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
                              (showOfflineQueue ? 0.28 : 0.45),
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
                                      : (isFacilityTab
                                          ? 'Belum ada peminjaman alat atau fasilitas'
                                          : 'Belum ada tiket'),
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
                  onRefresh: () =>
                      ref.read(userTicketProvider.notifier).refresh(),
                  color: const Color(0xFF00B8D9),
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      12,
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
                      return TicketCard(
                        ticket: ticket,
                        showFacilityDetails: isFacilityTab,
                        onQuickReportReturn: isFacilityTab &&
                                ticket.isEquipmentLoan &&
                                ticket.canLaporKembali &&
                                ticket.isSudahDiserahkan
                            ? () => _handleQuickReportReturn(ticket)
                            : null,
                        onQuickFinishBooking:
                            isFacilityTab && ticket.canFinishBookingEarly
                                ? () => _handleQuickFinishRoom(ticket)
                                : null,
                        onTap: () {
                          context.push('/tickets/user/detail', extra: ticket);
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
      bottomNavigationBar: const UserBottomNav(currentIndex: 1),
      floatingActionButton: CustomFloatingActionButton(
        icon: Icons.add,
        onPressed: () {
          context.push('/tickets/create');
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }
}
