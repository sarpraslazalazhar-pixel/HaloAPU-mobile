import 'package:halo_apu_mobile/domain/models/ticket_model.dart';

/// Filter daftar tiket tersimpan secara lokal saat perangkat offline atau
/// ketika kombinasi filter/pencarian tertentu belum tersimpan di cache terpisah.
List<TicketModel> filterTicketsLocally(
  List<TicketModel> source, {
  List<String>? statuses,
  String? searchQuery,
}) {
  final normalizedStatuses = statuses
      ?.map((s) => s.trim().toLowerCase())
      .where((s) => s.isNotEmpty)
      .toSet();
  final q = searchQuery?.trim().toLowerCase() ?? '';

  return source.where((ticket) {
    if (normalizedStatuses != null && normalizedStatuses.isNotEmpty) {
      final key = _ticketStatusKey(ticket.status);
      if (!normalizedStatuses.contains(key)) {
        return false;
      }
    }

    if (q.isNotEmpty) {
      final haystack = [
        ticket.id,
        ticket.title,
        ticket.category,
        ticket.requesterName,
        ticket.assignedTo ?? '',
        ticket.bookingNamaAset ?? '',
      ].join(' ').toLowerCase();
      if (!haystack.contains(q)) {
        return false;
      }
    }

    return true;
  }).toList();
}

String _ticketStatusKey(TicketStatus status) {
  switch (status) {
    case TicketStatus.open:
      return 'open';
    case TicketStatus.processing:
      return 'on_proses';
    case TicketStatus.solved:
      return 'solve';
    case TicketStatus.rejected:
      return 'reject';
    case TicketStatus.cancelled:
      return 'dibatalkan';
    case TicketStatus.pending:
      return 'pending';
    case TicketStatus.needRevision:
      return 'need_revision';
  }
}
