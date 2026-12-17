import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/core/utils/date_formatter.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';

/// Bagian antrean tiket offline yang tampil di Daftar Tiket maupun Bottom Sheet.
class PendingTicketQueueSection extends ConsumerWidget {
  final EdgeInsetsGeometry padding;
  final Future<void> Function(PendingTicketItem item)? onRetryItem;
  final void Function(PendingTicketItem item)? onEditItem;
  final Future<void> Function(PendingTicketItem item)? onDeleteItem;
  final Future<void> Function()? onRetryAll;

  const PendingTicketQueueSection({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 4),
    this.onRetryItem,
    this.onEditItem,
    this.onDeleteItem,
    this.onRetryAll,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(pendingTicketsProvider);
    final isOnline = ref.watch(connectivityProvider);

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final hasSyncable = items.any(
      (item) =>
          item.status == PendingTicketStatus.queued ||
          item.status == PendingTicketStatus.failed,
    );

    return Padding(
      padding: padding,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.cloud_upload_outlined,
                    size: 18,
                    color: Color(0xFFB45309),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Antrean Tiket Offline (${items.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: Color(0xFF78350F),
                        ),
                      ),
                      Text(
                        isOnline
                            ? 'Siap disinkronkan ke server.'
                            : 'Tersimpan aman di HP hingga koneksi kembali.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasSyncable)
                  TextButton.icon(
                    onPressed: () => _handleRetryAll(context),
                    icon: const Icon(Icons.sync_rounded, size: 15),
                    label: const Text(
                      'Kirim Semua',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFB45309),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _PendingTicketCard(
                  item: item,
                  onRetry: () => _handleRetryItem(context, item),
                  onEdit: () => _handleEditItem(context, item),
                  onDelete: () => _handleDeleteItem(context, item),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleRetryAll(BuildContext context) async {
    if (onRetryAll != null) {
      await onRetryAll!();
      return;
    }
    final synced = await PendingTicketService().processQueue(includeFailed: true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: synced > 0 ? AppTheme.success : AppTheme.oceanWater,
        content: Text(
          synced > 0
              ? '$synced tiket antrian berhasil dikirim ke server'
              : 'Mencoba mengirim ulang antrean tiket...',
        ),
      ),
    );
  }

  Future<void> _handleRetryItem(
    BuildContext context,
    PendingTicketItem item,
  ) async {
    if (onRetryItem != null) {
      await onRetryItem!(item);
      return;
    }
    final synced = await PendingTicketService().retryItem(item.queueId);
    if (!context.mounted) return;
    if (synced > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppTheme.success,
          content: Text('Tiket "${item.subUnitName}" berhasil dikirim ke server'),
        ),
      );
    }
  }

  void _handleEditItem(BuildContext context, PendingTicketItem item) {
    if (onEditItem != null) {
      onEditItem!(item);
      return;
    }
    context.push('/tickets/create', extra: item);
  }

  Future<void> _handleDeleteItem(
    BuildContext context,
    PendingTicketItem item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Hapus Tiket Antrean?'),
        content: Text(
          'Tiket "${item.subUnitName}" beserta ${item.attachmentCount} lampiran lokal akan dihapus dari HP dan tidak jadi dikirim.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.danger,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 40),
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    if (onDeleteItem != null) {
      await onDeleteItem!(item);
    } else {
      await PendingTicketService().deleteItem(item.queueId);
    }
  }
}

class _PendingTicketCard extends StatelessWidget {
  final PendingTicketItem item;
  final VoidCallback onRetry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PendingTicketCard({
    required this.item,
    required this.onRetry,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final badge = _statusStyle(item.status);
    final previews = item.previewLines;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: item.status == PendingTicketStatus.failed
              ? AppTheme.danger.withValues(alpha: 0.45)
              : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.subUnitName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.unitName} • ${formatDateTime(item.createdAt.toLocal())}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.slateGrey,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badge.bg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.status == PendingTicketStatus.syncing)
                      const Padding(
                        padding: EdgeInsets.only(right: 5),
                        child: SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: Color(0xFF0369A1),
                          ),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(badge.icon, size: 12, color: badge.fg),
                      ),
                    Text(
                      badge.label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: badge.fg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (previews.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...previews.map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '${line.label}: ${line.value}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
            ),
          ],
          if (item.attachmentCount > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.attach_file_rounded,
                  size: 13.5,
                  color: Color(0xFF0284C7),
                ),
                const SizedBox(width: 4),
                Text(
                  '${item.attachmentCount} lampiran tersimpan di HP',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0284C7),
                  ),
                ),
              ],
            ),
          ],
          if (item.status == PendingTicketStatus.failed &&
              item.lastError != null &&
              item.lastError!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                item.lastError!,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFFB91C1C),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ] else if (item.status == PendingTicketStatus.queued &&
              item.retryCount > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Percobaan ke-${item.retryCount} gagal terkoneksi, mencoba ulang otomatis.',
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFFB45309),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              if (item.status != PendingTicketStatus.syncing &&
                  item.status != PendingTicketStatus.authRequired)
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.send_rounded, size: 14),
                  label: const Text(
                    'Kirim Ulang',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.brilliantBlue,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              if (item.status != PendingTicketStatus.syncing)
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 14),
                  label: const Text(
                    'Edit di Form',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF334155),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              const Spacer(),
              IconButton(
                onPressed: item.status == PendingTicketStatus.syncing
                    ? null
                    : onDelete,
                tooltip: 'Hapus dari antrean',
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                color: AppTheme.danger,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static ({String label, Color bg, Color fg, IconData icon}) _statusStyle(
    PendingTicketStatus status,
  ) {
    switch (status) {
      case PendingTicketStatus.syncing:
        return (
          label: 'Sedang Mengirim...',
          bg: const Color(0xFFE0F2FE),
          fg: const Color(0xFF0369A1),
          icon: Icons.sync_rounded,
        );
      case PendingTicketStatus.failed:
        return (
          label: 'Perlu Diperbaiki',
          bg: const Color(0xFFFEE2E2),
          fg: const Color(0xFFB91C1C),
          icon: Icons.error_outline_rounded,
        );
      case PendingTicketStatus.authRequired:
        return (
          label: 'Menunggu Login Ulang',
          bg: const Color(0xFFF1F5F9),
          fg: const Color(0xFF475569),
          icon: Icons.lock_clock_outlined,
        );
      case PendingTicketStatus.queued:
        return (
          label: 'Menunggu Jaringan',
          bg: const Color(0xFFFEF3C7),
          fg: const Color(0xFFB45309),
          icon: Icons.schedule_rounded,
        );
    }
  }
}

/// Bottom sheet untuk melihat dan mengelola antrean tiket offline dari layar mana pun.
class PendingTicketQueueSheet {
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.35,
        maxChildSize: 0.9,
        expand: false,
        builder: (sheetCtx, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Tiket Tersimpan Offline',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: scrollController,
                    padding: const EdgeInsets.only(bottom: 24),
                    child: const PendingTicketQueueSection(
                      padding: EdgeInsets.fromLTRB(16, 6, 16, 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
