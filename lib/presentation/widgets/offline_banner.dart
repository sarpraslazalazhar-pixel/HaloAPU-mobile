import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/pending_ticket_queue_section.dart';

/// Banner tipis indikator status koneksi (offline / sinyal lemah) & antrian tiket.
class OfflineBanner extends ConsumerStatefulWidget {
  final VoidCallback? onRetry;

  const OfflineBanner({super.key, this.onRetry});

  @override
  ConsumerState<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends ConsumerState<OfflineBanner> {
  bool _sending = false;

  @override
  Widget build(BuildContext context) {
    final isOnline = ref.watch(connectivityProvider);
    final quality = ref.watch(networkQualityProvider);
    final pendingCount = ref.watch(pendingTicketCountProvider);
    final queuedItems = ref.watch(pendingTicketsProvider);
    final pending = math.max(pendingCount, queuedItems.length);

    final offline = !isOnline;
    final slow = isOnline && quality == NetworkQuality.slow;

    if (!offline && !slow && pending == 0) {
      return const SizedBox.shrink();
    }

    final failedCount = queuedItems
        .where((i) => i.status == PendingTicketStatus.failed)
        .length;
    final authCount = queuedItems
        .where((i) => i.status == PendingTicketStatus.authRequired)
        .length;
    final retryableCount = math.max(0, pending - failedCount - authCount);

    late final Color bgColor;
    late final IconData icon;
    late final String text;

    if (offline) {
      bgColor = AppTheme.warning;
      icon = Icons.wifi_off_rounded;
      text = pending > 0
          ? 'Mode Offline • Data tersimpan ($pending tiket antre dikirim)'
          : 'Mode Offline • Menampilkan data tersimpan';
    } else if (slow) {
      bgColor = const Color(0xFFD97706);
      icon = Icons.signal_cellular_alt_1_bar_rounded;
      text = pending > 0
          ? 'Sinyal lemah • $pending tiket siap dikirim otomatis'
          : 'Sinyal internet lemah • Memuat data secara bertahap';
    } else if (failedCount > 0 && retryableCount == 0) {
      bgColor = AppTheme.danger;
      icon = Icons.error_outline_rounded;
      text = '$failedCount tiket antrean gagal terkirim • Perlu ditinjau';
    } else {
      bgColor = AppTheme.oceanWater;
      icon = Icons.sync_rounded;
      text = failedCount > 0
          ? '$pending tiket menunggu ($failedCount perlu ditinjau)'
          : '$pending tiket menunggu dikirim otomatis';
    }

    return Material(
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 17, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (queuedItems.isNotEmpty)
              TextButton(
                onPressed: () => PendingTicketQueueSheet.show(context),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Lihat'),
              ),
            if (!offline && retryableCount > 0)
              TextButton(
                onPressed: _sending ? null : _flushNow,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(_sending ? 'Mengirim…' : 'Kirim'),
              )
            else if (widget.onRetry != null && queuedItems.isEmpty)
              TextButton(
                onPressed: () {
                  ref.read(connectivityProvider.notifier).checkNow();
                  widget.onRetry?.call();
                },
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Muat Ulang'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _flushNow() async {
    setState(() => _sending = true);
    final synced = await PendingTicketService().processQueue();
    if (mounted) {
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            synced > 0
                ? '$synced tiket antrian berhasil dikirim ke server'
                : 'Mencoba mengirim ulang tiket...',
          ),
          backgroundColor: synced > 0 ? AppTheme.success : AppTheme.oceanWater,
        ),
      );
    }
  }
}
