import 'package:flutter/material.dart';
import 'package:halo_apu_mobile/core/utils/date_formatter.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';

/// Kartu informasi jadwal booking ruangan/kendaraan beserta aksi konfirmasi
/// pemakaian/pembatalan (khusus informasi ke petugas / Admin GA & Superadmin)
/// dan penyelesaian lebih awal untuk ruangan.
class BookingActionCard extends StatelessWidget {
  final TicketModel ticket;
  final bool showWithoutActions;
  final bool isLoading;
  final Future<void> Function(String confirmationType, String? catatan)?
      onConfirmBooking;
  final VoidCallback? onFinishEarly;

  const BookingActionCard({
    super.key,
    required this.ticket,
    this.showWithoutActions = true,
    this.isLoading = false,
    this.onConfirmBooking,
    this.onFinishEarly,
  });

  @override
  Widget build(BuildContext context) {
    final confirmationStatus = ticket.bookingUserConfirmationStatus;
    final hasConfirmationActions =
        onConfirmBooking != null &&
        (ticket.canConfirmBookingUse || ticket.canConfirmBookingCancel);
    final hasConfirmationState =
        confirmationStatus != null || hasConfirmationActions;

    if (!ticket.hasBooking) {
      return const SizedBox.shrink();
    }

    if (ticket.isEquipmentLoan &&
        !ticket.canFinishBookingEarly &&
        !hasConfirmationState) {
      return const SizedBox.shrink();
    }

    if (!showWithoutActions &&
        !ticket.canFinishBookingEarly &&
        !hasConfirmationState) {
      return const SizedBox.shrink();
    }

    final isCancelInfo = confirmationStatus == 'confirmed_cancel';
    final confirmedAtFormatted = ticket.bookingUserConfirmedAt != null
        ? formatDateTime(parseToLocal(ticket.bookingUserConfirmedAt!))
        : '';

    return Container(
      margin: const EdgeInsets.only(top: 10),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.meeting_room_outlined,
                size: 18,
                color: Color(0xFF0284C7),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ticket.bookingNamaAset ?? 'Reservasi Fasilitas',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  ticket.bookingStatusLabel ?? ticket.bookingStatus ?? '-',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0369A1),
                  ),
                ),
              ),
            ],
          ),
          if (ticket.bookingWaktu != null) ...[
            const SizedBox(height: 6),
            Text(
              'Jadwal: ${ticket.bookingWaktu!}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
          ],
          if (confirmationStatus != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isCancelInfo
                    ? const Color(0xFFFFFBEB)
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCancelInfo
                      ? const Color(0xFFFDE68A)
                      : const Color(0xFFA7F3D0),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isCancelInfo
                        ? Icons.warning_amber_rounded
                        : Icons.verified_outlined,
                    size: 18,
                    color: isCancelInfo
                        ? const Color(0xFFD97706)
                        : const Color(0xFF059669),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ticket.bookingUserConfirmationLabel ??
                              confirmationStatus,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isCancelInfo
                                ? const Color(0xFF92400E)
                                : const Color(0xFF065F46),
                          ),
                        ),
                        if (ticket.bookingUserConfirmedBy != null ||
                            confirmedAtFormatted.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (ticket.bookingUserConfirmedBy != null)
                                'Oleh ${ticket.bookingUserConfirmedBy!}',
                              if (confirmedAtFormatted.isNotEmpty)
                                confirmedAtFormatted,
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ],
                        if (ticket.bookingUserConfirmationNote != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${isCancelInfo ? 'Alasan' : 'Catatan'}: ${ticket.bookingUserConfirmationNote!}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        const Text(
                          'Informasi ini dikirim ke petugas / Admin GA & Superadmin (tidak mengubah status tiket).',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (hasConfirmationActions) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (ticket.canConfirmBookingUse)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isLoading
                          ? null
                          : () => _openConfirmDialog(
                                context,
                                'confirmed_use',
                              ),
                      icon: const Icon(
                        Icons.verified_outlined,
                        size: 16,
                      ),
                      label: Text(
                        confirmationStatus == 'confirmed_use'
                            ? 'Perbarui Pakai'
                            : 'Konfirmasi Pakai',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF047857),
                        backgroundColor: const Color(0xFFECFDF5),
                        side: const BorderSide(color: Color(0xFF6EE7B7)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                if (ticket.canConfirmBookingUse &&
                    ticket.canConfirmBookingCancel)
                  const SizedBox(width: 8),
                if (ticket.canConfirmBookingCancel)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isLoading
                          ? null
                          : () => _openConfirmDialog(
                                context,
                                'confirmed_cancel',
                              ),
                      icon: const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                      ),
                      label: Text(
                        confirmationStatus == 'confirmed_cancel'
                            ? 'Perbarui Batal'
                            : 'Info Pembatalan',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFB45309),
                        backgroundColor: const Color(0xFFFFFBEB),
                        side: const BorderSide(color: Color(0xFFFCD34D)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (ticket.canFinishBookingEarly && onFinishEarly != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: ElevatedButton.icon(
                onPressed: isLoading ? null : onFinishEarly,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                label: const Text(
                  'Selesaikan Pemakaian Ruangan',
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
    );
  }

  Future<void> _openConfirmDialog(
    BuildContext context,
    String confirmationType,
  ) async {
    final callback = onConfirmBooking;
    if (callback == null) return;

    final result = await showDialog<_ConfirmationDialogResult>(
      context: context,
      builder: (_) => _BookingConfirmationDialog(
        confirmationType: confirmationType,
        assetName: ticket.bookingNamaAset ?? 'aset ini',
      ),
    );

    if (result != null && result.confirmed) {
      await callback(confirmationType, result.note);
    }
  }
}

class _ConfirmationDialogResult {
  final bool confirmed;
  final String? note;

  const _ConfirmationDialogResult({
    required this.confirmed,
    this.note,
  });
}

class _BookingConfirmationDialog extends StatefulWidget {
  final String confirmationType;
  final String assetName;

  const _BookingConfirmationDialog({
    required this.confirmationType,
    required this.assetName,
  });

  @override
  State<_BookingConfirmationDialog> createState() =>
      _BookingConfirmationDialogState();
}

class _BookingConfirmationDialogState
    extends State<_BookingConfirmationDialog> {
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCancel = widget.confirmationType == 'confirmed_cancel';

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        isCancel ? 'Informasikan Pembatalan Jadwal' : 'Konfirmasi Pemakaian',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isCancel
                  ? 'Kirim pemberitahuan bahwa ${widget.assetName} batal digunakan. Informasi diteruskan ke petugas / Admin GA dan Superadmin tanpa mengubah status tiket.'
                  : 'Konfirmasikan bahwa ${widget.assetName} jadi/sedang digunakan sesuai jadwal. Informasi diteruskan ke petugas / Admin GA dan Superadmin tanpa mengubah status tiket.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: isCancel
                    ? 'Alasan Pembatalan (Opsional)'
                    : 'Catatan Tambahan (Opsional)',
                hintText: isCancel
                    ? 'Contoh: Agenda ditunda ke minggu depan'
                    : 'Contoh: Sudah mulai dipakai sesuai jadwal',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            final trimmed = _noteController.text.trim();
            Navigator.pop(
              context,
              _ConfirmationDialogResult(
                confirmed: true,
                note: trimmed.isEmpty ? null : trimmed,
              ),
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor:
                isCancel ? const Color(0xFFD97706) : const Color(0xFF059669),
            foregroundColor: Colors.white,
          ),
          child: const Text('Kirim Informasi'),
        ),
      ],
    );
  }
}
