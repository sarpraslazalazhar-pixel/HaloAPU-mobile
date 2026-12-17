import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/services/session_manager.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/domain/models/monitor_asset_model.dart';
import 'package:halo_apu_mobile/domain/models/monitor_calendar_model.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/monitor_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/app_error_view.dart';
import 'package:halo_apu_mobile/presentation/widgets/offline_banner.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';
import 'package:halo_apu_mobile/presentation/widgets/entrance_animation.dart';

class MonitorScreen extends ConsumerStatefulWidget {
  const MonitorScreen({super.key});

  @override
  ConsumerState<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends ConsumerState<MonitorScreen> {
  int _selectedIndex = 0; // 0 for Aset, 1 for Kalender
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(monitorProvider.notifier).refresh());
  }


  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(connectivityProvider, (prev, next) {
      if (prev == false && next == true) {
        ref.read(monitorProvider.notifier).refresh();
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAFC),
      appBar: AppBar(
        title: const Text('Pantauan Langsung', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedIndex = 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _selectedIndex == 0 ? const Color(0xFF0066FF) : Colors.transparent,
                          borderRadius: BorderRadius.circular(25),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'List Reservasi',
                          style: TextStyle(
                            color: _selectedIndex == 0 ? Colors.white : Colors.grey.shade700,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedIndex = 1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _selectedIndex == 1 ? const Color(0xFF00B8D9) : Colors.transparent,
                          borderRadius: BorderRadius.circular(25),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Jadwal Reservasi',
                          style: TextStyle(
                            color: _selectedIndex == 1 ? Colors.white : Colors.grey.shade700,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          OfflineBanner(
            onRetry: () => ref.read(monitorProvider.notifier).refresh(),
          ),
          Expanded(
            child: _selectedIndex == 0
                ? const _AssetListView()
                : const _CalendarView(),
          ),
        ],
      ),
    );
  }
}

class _AssetListView extends ConsumerWidget {
  const _AssetListView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(monitorProvider);

    return state.assets.when(
      data: (assets) {
        if (assets.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.monitor_heart_outlined, size: 64, color: Colors.grey.shade300),
                const SizedBox(height: 16),
                Text('Belum ada data aset yang dipantau', style: TextStyle(color: Colors.grey.shade600)),
              ],
            ),
          );
        }

        // Group assets by tipe
        final Map<String, List<MonitorAssetModel>> groupedAssets = {};
        for (var asset in assets) {
          final type = asset.tipe.isEmpty ? 'Lainnya' : asset.tipe;
          if (!groupedAssets.containsKey(type)) {
            groupedAssets[type] = [];
          }
          groupedAssets[type]!.add(asset);
        }

        return RefreshIndicator(
          onRefresh: () => ref.read(monitorProvider.notifier).refresh(),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: groupedAssets.keys.length,
            itemBuilder: (context, index) {
              final type = groupedAssets.keys.elementAt(index);
              final typeAssets = groupedAssets[type]!;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EntranceAnimation(
                    delay: Duration(milliseconds: 100 * index),
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 12, top: index == 0 ? 0 : 16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF), // Light blue bg
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          type,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF3B82F6), // Blue text
                          ),
                        ),
                      ),
                    ),
                  ),
                  ...typeAssets.map((asset) => EntranceAnimation(
                        delay: Duration(milliseconds: 100 * index + 50),
                        child: _AssetCard(
                          asset: asset,
                          onFinishBooking:
                              (asset.canFinishEarly && asset.ticketId != null)
                                  ? () => _handleFinishBookingEarly(
                                        context,
                                        ref,
                                        asset,
                                      )
                                  : null,
                        ),
                      )),
                ],
              );
            },
          ),
        );
      },
      loading: () => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 4,
        itemBuilder: (context, index) => const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: ShimmerBox(height: 120, radius: 20),
        ),
      ),
      error: (err, stack) => AppErrorView(
        error: err,
        fullPage: false,
        onRetry: () => ref.read(monitorProvider.notifier).refresh(),
        onLogin: () => SessionManager.instance.forceReLogin(),
      ),
    );
  }

  Future<void> _handleFinishBookingEarly(
    BuildContext context,
    WidgetRef ref,
    MonitorAssetModel asset,
  ) async {
    final ticketId = asset.ticketId;
    if (ticketId == null) return;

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
              'Ruangan ${asset.namaAset} akan ditandai selesai sekarang dan statusnya di Live Monitor langsung kembali Tersedia.',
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

    if (confirmed != true || !context.mounted) return;

    final res = await TicketService().finishBookingEarly(
      ticketId.toString(),
      catatan: note.isEmpty ? null : note,
    );
    if (!context.mounted) return;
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
      ref.read(monitorProvider.notifier).refresh();
    }
  }
}

class _AssetCard extends StatelessWidget {
  final MonitorAssetModel asset;
  final VoidCallback? onFinishBooking;
  const _AssetCard({required this.asset, this.onFinishBooking});

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    Color statusBgColor;

    switch (asset.status) {
      case 'Tersedia':
        statusColor = const Color(0xFF22C55E); // Green
        statusBgColor = const Color(0xFFECFDF5);
        break;
      case 'Sedang Dipakai':
        statusColor = const Color(0xFFEF4444); // Red
        statusBgColor = const Color(0xFFFEF2F2);
        break;
      case 'Selesai Digunakan':
        statusColor = const Color(0xFF64748B); // Slate
        statusBgColor = const Color(0xFFF1F5F9);
        break;
      case 'Dipesan':
      case 'Menunggu Persetujuan':
      default:
        statusColor = const Color(0xFFF59E0B); // Orange
        statusBgColor = const Color(0xFFFFFBEB);
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        asset.tipe.toLowerCase().contains('kendaraan') || asset.tipe.toLowerCase().contains('mobil')
                            ? Icons.directions_car
                            : Icons.meeting_room,
                        color: Colors.grey.shade500,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          asset.namaAset,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: statusBgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: statusColor.withValues(alpha: 0.2)),
                  ),
                  child: Text(
                    asset.status,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (asset.user != null) ...[
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.person_outline, size: 16, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      asset.user!,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF475569)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.access_time, size: 16, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      asset.waktu ?? '',
                      style: const TextStyle(fontSize: 14, color: Color(0xFF475569)),
                    ),
                  ),
                ],
              ),
              if (asset.userConfirmationLabel != null &&
                  asset.userConfirmationLabel!.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: asset.userConfirmationStatus == 'confirmed_cancel'
                        ? const Color(0xFFFFFBEB)
                        : const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: asset.userConfirmationStatus == 'confirmed_cancel'
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFFA7F3D0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            asset.userConfirmationStatus == 'confirmed_cancel'
                                ? Icons.warning_amber_rounded
                                : Icons.verified_outlined,
                            size: 14,
                            color: asset.userConfirmationStatus == 'confirmed_cancel'
                                ? const Color(0xFFB45309)
                                : const Color(0xFF047857),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              asset.userConfirmationLabel!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: asset.userConfirmationStatus == 'confirmed_cancel'
                                    ? const Color(0xFF92400E)
                                    : const Color(0xFF065F46),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (asset.userConfirmationNote != null &&
                          asset.userConfirmationNote!.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          asset.userConfirmationNote!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
            if (onFinishBooking != null) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 38,
                child: ElevatedButton.icon(
                  onPressed: onFinishBooking,
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                  label: const Text(
                    'Selesaikan Ruangan',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CalendarView extends ConsumerWidget {
  const _CalendarView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(monitorProvider);

    return state.calendar.when(
      data: (calendarData) {
        if (calendarData.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.calendar_today_outlined, size: 64, color: Colors.grey.shade300),
                const SizedBox(height: 16),
                Text('Belum ada jadwal booking', style: TextStyle(color: Colors.grey.shade600)),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () => ref.read(monitorProvider.notifier).refresh(),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: calendarData.length,
            itemBuilder: (context, index) {
              final dateGroup = calendarData[index];
              return EntranceAnimation(
                delay: Duration(milliseconds: 100 * index),
                child: _CalendarDayGroup(dateGroup: dateGroup),
              );
            },
          ),
        );
      },
      loading: () => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 3,
        itemBuilder: (context, index) => const Padding(
          padding: EdgeInsets.only(bottom: 24),
          child: ShimmerBox(height: 180, radius: 20),
        ),
      ),
      error: (err, stack) => AppErrorView(
        error: err,
        fullPage: false,
        onRetry: () => ref.read(monitorProvider.notifier).refresh(),
        onLogin: () => SessionManager.instance.forceReLogin(),
      ),
    );
  }
}

class _CalendarDayGroup extends StatelessWidget {
  final MonitorCalendarModel dateGroup;
  const _CalendarDayGroup({required this.dateGroup});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: const Color(0xFF00B8D9),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _formatDate(dateGroup.date),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF334155),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...dateGroup.bookings.map((b) => _CalendarBookingCard(booking: b)),
        ],
      ),
    );
  }

  String _formatDate(String dateString) {
    // Basic formatting for YYYY-MM-DD
    try {
      final date = DateTime.parse(dateString);
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    } catch (e) {
      return dateString;
    }
  }
}

class _CalendarBookingCard extends StatelessWidget {
  final MonitorCalendarItemModel booking;
  const _CalendarBookingCard({required this.booking});

  String _formatStatusLabel(String rawStatus) {
    switch (rawStatus.trim().toLowerCase()) {
      case 'open':
        return 'MENUNGGU PERSETUJUAN';
      case 'on_proses':
      case 'disetujui':
        return 'DISETUJUI';
      default:
        return rawStatus.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    final normalizedStatus = booking.status.trim().toLowerCase();
    final dailySlotText = (booking.waktuHariIni != null && booking.waktuHariIni!.trim().isNotEmpty)
        ? booking.waktuHariIni!
        : (booking.dayStartTime != null && booking.dayEndTime != null
            ? '${booking.dayStartTime} - ${booking.dayEndTime}'
            : null);
    final multiDayLabelParts = <String>[
      if (booking.dayIndex != null && booking.totalDays != null)
        'Hari ${booking.dayIndex}/${booking.totalDays}',
      if (dailySlotText != null) dailySlotText,
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              booking.tipe.toLowerCase().contains('kendaraan') || booking.tipe.toLowerCase().contains('mobil')
                  ? Icons.directions_car
                  : Icons.meeting_room,
              color: const Color(0xFF3B82F6),
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  booking.namaAset,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1E293B)),
                ),
                const SizedBox(height: 4),
                Text(
                  '${booking.user} • ${booking.waktu}',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                if (booking.isMultiDay && multiDayLabelParts.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Text(
                      multiDayLabelParts.join(' • '),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  _formatStatusLabel(booking.status),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: normalizedStatus == 'open' ? const Color(0xFFF59E0B) : const Color(0xFF0066FF),
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
