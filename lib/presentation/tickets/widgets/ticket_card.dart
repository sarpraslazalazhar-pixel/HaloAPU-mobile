import 'package:flutter/material.dart';
import 'package:halo_apu_mobile/core/utils/date_formatter.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'loan_sheet_components.dart';

class TicketCard extends StatelessWidget {
  final TicketModel ticket;
  final VoidCallback onTap;
  final bool showLoanDetails;
  final bool showFacilityDetails;
  final bool showPersonalLoanBadge;
  final VoidCallback? onQuickHandover;
  final VoidCallback? onQuickReturn;
  final VoidCallback? onQuickReportReturn;
  final VoidCallback? onQuickFinishBooking;

  const TicketCard({
    super.key,
    required this.ticket,
    required this.onTap,
    this.showLoanDetails = false,
    this.showFacilityDetails = false,
    this.showPersonalLoanBadge = false,
    this.onQuickHandover,
    this.onQuickReturn,
    this.onQuickReportReturn,
    this.onQuickFinishBooking,
  });

  (Color bg, Color text, IconData icon) _getStatusVisual(TicketStatus status) {
    switch (status) {
      case TicketStatus.open:
        return (
          const Color(0xFFE0F2FE),
          const Color(0xFF0284C7),
          Icons.schedule_rounded,
        );
      case TicketStatus.processing:
        return (
          const Color(0xFFFEF3C7),
          const Color(0xFFD97706),
          Icons.settings_suggest_rounded,
        );
      case TicketStatus.solved:
        return (
          const Color(0xFFDCFCE7),
          const Color(0xFF16A34A),
          Icons.check_circle_rounded,
        );
      case TicketStatus.rejected:
        return (
          const Color(0xFFFEE2E2),
          const Color(0xFFDC2626),
          Icons.cancel_rounded,
        );
      case TicketStatus.needRevision:
        return (
          const Color(0xFFF3E8FF),
          const Color(0xFF7C3AED),
          Icons.edit_note_rounded,
        );
      case TicketStatus.cancelled:
        return (
          const Color(0xFFF1F5F9),
          const Color(0xFF64748B),
          Icons.block_rounded,
        );
      case TicketStatus.pending:
        return (
          const Color(0xFFF1F5F9),
          const Color(0xFF64748B),
          Icons.pause_circle_outline_rounded,
        );
    }
  }

  (IconData icon, Color color) _getCategoryVisual(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('kendaraan') || lower.contains('mobil') || lower.contains('motor')) {
      return (Icons.directions_car_rounded, const Color(0xFF0284C7));
    }
    if (lower.contains('it') || lower.contains('komputer') || lower.contains('jaringan') || lower.contains('laptop')) {
      return (Icons.devices_rounded, const Color(0xFF6366F1));
    }
    if (lower.contains('ruangan') || lower.contains('aula') || lower.contains('rapat')) {
      return (Icons.meeting_room_rounded, const Color(0xFF0D9488));
    }
    if (lower.contains('sarpras') || lower.contains('gedung') || lower.contains('ac') || lower.contains('listrik')) {
      return (Icons.build_rounded, const Color(0xFFD97706));
    }
    return (Icons.folder_open_rounded, const Color(0xFF00768C));
  }

  IconData _getFieldIcon(String key, String value) {
    final lowerKey = key.toLowerCase();
    final val = value.trim();

    // Deteksi tanggal (YYYY-MM-DD)
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(val) || lowerKey.contains('tgl') || lowerKey.contains('tanggal') || lowerKey.contains('date')) {
      return Icons.calendar_today_outlined;
    }
    // Deteksi jam / waktu (HH:MM)
    if (RegExp(r'^\d{1,2}:\d{2}').hasMatch(val) || lowerKey.contains('jam') || lowerKey.contains('waktu') || lowerKey.contains('time')) {
      return Icons.access_time_rounded;
    }
    // Deteksi lokasi
    if (lowerKey.contains('tujuan') || lowerKey.contains('lokasi') || lowerKey.contains('alamat') || lowerKey.contains('ruang') || lowerKey.contains('tempat')) {
      return Icons.location_on_outlined;
    }
    // Deteksi jumlah / penumpang / peserta
    if (lowerKey.contains('penumpang') || lowerKey.contains('orang') || lowerKey.contains('peserta') || lowerKey.contains('jumlah') || lowerKey.contains('unit')) {
      return Icons.people_outline_rounded;
    }
    // Deteksi keperluan / deskripsi / materi
    if (lowerKey.contains('keperluan') || lowerKey.contains('keterangan') || lowerKey.contains('alasan') || lowerKey.contains('materi') || lowerKey.contains('agenda')) {
      return Icons.assignment_outlined;
    }
    if (lowerKey.contains('driver') || lowerKey.contains('sopir')) {
      return Icons.person_outline_rounded;
    }
    return Icons.info_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final statusVisual = _getStatusVisual(ticket.status);
    final categoryVisual = _getCategoryVisual(ticket.category);
    final summaryItems = ticket.summaryItems;
    final highlightMyReturn = showPersonalLoanBadge && ticket.needsMyReturn;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: highlightMyReturn ? const Color(0xFFFFFBEB) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlightMyReturn
              ? const Color(0xFFF59E0B)
              : const Color(0xFFE2E8F0),
          width: highlightMyReturn ? 1.6 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: Kategori & Status Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Kategori Pill
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              categoryVisual.$1,
                              size: 14,
                              color: categoryVisual.$2,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                ticket.category,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.blueGrey.shade800,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (ticket.source.toLowerCase() == 'mobile') ...[
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.smartphone_rounded,
                                size: 12, color: Color(0xFF2563EB)),
                            SizedBox(width: 4),
                            Text(
                              'Mobile',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2563EB),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    // Status Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusVisual.$1,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: statusVisual.$2.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            statusVisual.$3,
                            size: 13,
                            color: statusVisual.$2,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            ticket.statusIndonesianLabel,
                            style: TextStyle(
                              color: statusVisual.$2,
                              fontWeight: FontWeight.bold,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Judul Tiket
                Text(
                  ticket.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),

                const SizedBox(height: 10),

                // Ringkasan Form / Detail
                if (summaryItems.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: summaryItems.take(3).map((item) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _getFieldIcon(item.key, item.value),
                                size: 12.5,
                                color: const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 5),
                              if (item.key.isNotEmpty)
                                Text(
                                  '${item.key}: ',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              Flexible(
                                child: Text(
                                  item.value,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1E293B),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  )
                else if (ticket.formattedDescription.isNotEmpty && ticket.formattedDescription != '-')
                  Text(
                    ticket.formattedDescription,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),

                if (showLoanDetails || (showFacilityDetails && ticket.isEquipmentLoan)) ...[
                  const SizedBox(height: 10),
                  _buildLoanSummarySection(),
                ],

                if ((showFacilityDetails || onQuickFinishBooking != null) &&
                    ticket.hasBooking &&
                    (!ticket.isEquipmentLoan || ticket.canFinishBookingEarly)) ...[
                  const SizedBox(height: 10),
                  _buildBookingSummarySection(),
                ],

                const SizedBox(height: 12),

                const Divider(height: 1, color: Color(0xFFF1F5F9)),

                const SizedBox(height: 10),

                // Footer: Nomor ID & Tanggal Tiket & Requester
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '#${ticket.id}',
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatDateTime(ticket.createdAt),
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    if (ticket.requesterName.isNotEmpty)
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            const Icon(
                              Icons.person_outline_rounded,
                              size: 14,
                              color: Color(0xFF64748B),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                ticket.requesterName,
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      const Row(
                        children: [
                          Text(
                            'Detail',
                            style: TextStyle(
                              color: AppTheme.oceanWater,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: AppTheme.oceanWater,
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoanSummarySection() {
    final loanPill = resolveLoanStatusVisual(ticket);
    final serahCount = ticket.lampiranSerah.length;
    final pengajuanKembaliCount = ticket.lampiranPengajuanKembali.length;
    final kembaliCount = ticket.lampiranKembali.length;
    final totalLoanAttachments = serahCount + pengajuanKembaliCount + kembaliCount;
    final isReturnReported =
        ticket.isPengembalianDiajukan && !ticket.isSudahDikembalikan;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isReturnReported
            ? const Color(0xFFEEF2FF).withValues(alpha: 0.45)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isReturnReported
              ? const Color(0xFFC7D2FE)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showPersonalLoanBadge && ticket.isMyLoan) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: ticket.needsMyReturn
                    ? const Color(0xFFFEF3C7)
                    : const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: ticket.needsMyReturn
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFFC7D2FE),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    ticket.needsMyReturn
                        ? Icons.warning_amber_rounded
                        : Icons.person_pin_circle_outlined,
                    size: 14,
                    color: ticket.needsMyReturn
                        ? const Color(0xFFB45309)
                        : const Color(0xFF4338CA),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    ticket.needsMyReturn
                        ? 'Pinjaman Saya — Perlu Dikembalikan'
                        : 'Pinjaman Saya',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: ticket.needsMyReturn
                          ? const Color(0xFFB45309)
                          : const Color(0xFF4338CA),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: loanPill.bg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: loanPill.border),
                ),
                child: Text(
                  loanPill.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: loanPill.fg,
                  ),
                ),
              ),
              if (ticket.rentangWaktu != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 12,
                      color: AppTheme.slateGrey,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      ticket.rentangWaktu!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.slateGrey,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (ticket.alatText != null && ticket.alatText != '-') ...[
            const SizedBox(height: 6),
            Text(
              ticket.alatText!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E293B),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (isReturnReported) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFC7D2FE)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dilaporkan kembali: ${ticket.pengembalianDiajukanAtFormatted ?? '-'}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF3730A3),
                    ),
                  ),
                  if (ticket.catatanPengajuanKembali != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '"${ticket.catatanPengajuanKembali!}"',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: Color(0xFF4338CA),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (ticket.kondisiSerah != null ||
              ticket.kondisiKembali != null ||
              totalLoanAttachments > 0) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (ticket.kondisiSerah != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Serah: ',
                        style: TextStyle(fontSize: 11, color: AppTheme.slateGrey),
                      ),
                      LoanConditionBadge(kondisi: ticket.kondisiSerah),
                    ],
                  ),
                if (ticket.kondisiKembali != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Kembali: ',
                        style: TextStyle(fontSize: 11, color: AppTheme.slateGrey),
                      ),
                      LoanConditionBadge(kondisi: ticket.kondisiKembali),
                    ],
                  ),
                if (totalLoanAttachments > 0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.attach_file_rounded,
                        size: 13,
                        color: AppTheme.slateGrey,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'Lampiran: $totalLoanAttachments',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.slateGrey,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if ((ticket.canSerahkan && !isReturnReported && onQuickHandover != null) ||
              (ticket.canKembalikan && onQuickReturn != null)) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (ticket.canSerahkan && !isReturnReported && onQuickHandover != null)
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: ElevatedButton.icon(
                        onPressed: onQuickHandover,
                        icon: const Icon(Icons.inventory_2_outlined, size: 15),
                        label: const Text(
                          'Serahkan',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (ticket.canSerahkan &&
                    !isReturnReported &&
                    onQuickHandover != null &&
                    ticket.canKembalikan &&
                    onQuickReturn != null)
                  const SizedBox(width: 8),
                if (ticket.canKembalikan && onQuickReturn != null)
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: ticket.canSerahkan && !isReturnReported
                          ? OutlinedButton.icon(
                              onPressed: onQuickReturn,
                              icon: const Icon(
                                Icons.check_circle_outline_rounded,
                                size: 15,
                              ),
                              label: const Text(
                                'Kembalikan',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF047857),
                                side: const BorderSide(color: Color(0xFF6EE7B7)),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                minimumSize: const Size(0, 36),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            )
                          : ElevatedButton.icon(
                              onPressed: onQuickReturn,
                              icon: const Icon(
                                Icons.check_circle_outline_rounded,
                                size: 15,
                              ),
                              label: Text(
                                isReturnReported ? 'Konfirmasi Pengembalian' : 'Kembalikan',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                minimumSize: const Size(0, 36),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          ],
          if (ticket.canLaporKembali &&
              ticket.isSudahDiserahkan &&
              onQuickReportReturn != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 36,
              child: ElevatedButton.icon(
                onPressed: onQuickReportReturn,
                icon: const Icon(Icons.assignment_return_rounded, size: 15),
                label: const Text(
                  'Lapor Kembalikan Alat',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBookingSummarySection() {
    final label = ticket.bookingStatusLabel ?? ticket.bookingStatus ?? '-';
    final isActive = label == 'Sedang Dipakai';
    final isFinished = label == 'Selesai Digunakan';
    final isRejected = label == 'Ditolak' || label == 'Dibatalkan';

    final Color bg = isActive
        ? const Color(0xFFFEF3C7)
        : isFinished
            ? const Color(0xFFDCFCE7)
            : isRejected
                ? const Color(0xFFFEE2E2)
                : const Color(0xFFE0F2FE);
    final Color fg = isActive
        ? const Color(0xFFB45309)
        : isFinished
            ? const Color(0xFF15803D)
            : isRejected
                ? const Color(0xFFDC2626)
                : const Color(0xFF0369A1);

    final isRoom =
        (ticket.bookingTipe ?? '').toLowerCase().contains('ruang');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: fg,
                  ),
                ),
              ),
              if (ticket.bookingTipe != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isRoom
                          ? Icons.meeting_room_outlined
                          : Icons.directions_car_outlined,
                      size: 13,
                      color: AppTheme.slateGrey,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      ticket.bookingTipe!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.slateGrey,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (ticket.bookingNamaAset != null) ...[
            const SizedBox(height: 6),
            Text(
              ticket.bookingNamaAset!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
              ),
            ),
          ],
          if (ticket.bookingWaktu != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 13,
                  color: AppTheme.slateGrey,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    ticket.bookingWaktu!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.slateGrey,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (ticket.canFinishBookingEarly && onQuickFinishBooking != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 36,
              child: ElevatedButton.icon(
                onPressed: onQuickFinishBooking,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 15),
                label: const Text(
                  'Selesaikan Ruangan',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
