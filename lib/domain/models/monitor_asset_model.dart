class MonitorAssetModel {
  final String namaAset;
  final String tipe;
  final String status;
  final String? user;
  final String? waktu;
  final int? bookingId;
  final int? ticketId;
  final bool canFinishEarly;

  MonitorAssetModel({
    required this.namaAset,
    required this.tipe,
    required this.status,
    this.user,
    this.waktu,
    this.bookingId,
    this.ticketId,
    this.canFinishEarly = false,
  });

  factory MonitorAssetModel.fromJson(Map<String, dynamic> json) {
    final rawTicketId = json['ticket_id'];
    final parsedTicketId = rawTicketId is int
        ? rawTicketId
        : int.tryParse(rawTicketId?.toString() ?? '');

    return MonitorAssetModel(
      namaAset: json['nama_aset'] ?? '',
      tipe: json['tipe'] ?? '',
      status: json['status'] ?? 'Tersedia',
      user: json['user'],
      waktu: json['waktu'],
      bookingId: json['booking_id'],
      ticketId: parsedTicketId,
      canFinishEarly: json['can_finish_early'] == true,
    );
  }
}
