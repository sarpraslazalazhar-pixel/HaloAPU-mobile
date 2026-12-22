import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/data/repositories/cleaning_repository.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/presentation/widgets/auth_attachment_image.dart';

class CleaningRoomInfoSheet extends StatelessWidget {
  final CleaningScanResult result;
  final bool canOpenMonitor;

  const CleaningRoomInfoSheet({
    super.key,
    required this.result,
    this.canOpenMonitor = false,
  });

  static Future<void> show(
    BuildContext context, {
    required CleaningScanResult result,
    bool canOpenMonitor = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CleaningRoomInfoSheet(
        result: result,
        canOpenMonitor: canOpenMonitor,
      ),
    );
  }

  static ({String label, Color color}) _statusMeta(String status) {
    switch (status) {
      case 'completed_on_time':
        return (label: 'Tepat Waktu', color: AppTheme.success);
      case 'completed_late':
        return (label: 'Terlambat', color: AppTheme.warning);
      case 'in_progress':
        return (label: 'Sedang Berjalan', color: AppTheme.oceanWater);
      case 'missed':
        return (label: 'Terlewat', color: AppTheme.danger);
      default:
        return (label: 'Belum Ada Log', color: Colors.grey);
    }
  }

  @override
  Widget build(BuildContext context) {
    final area = result.area;
    final last = result.lastCleaning;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.oceanWater.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.meeting_room_outlined,
                          color: AppTheme.oceanWater,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (area.parentName != null &&
                                area.parentName!.isNotEmpty)
                              Text(
                                area.parentName!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            Text(
                              area.name,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (area.code != null && area.code!.isNotEmpty)
                                  _chip(area.code!, Colors.blueGrey.shade700),
                                if (area.floorOrBuilding != null &&
                                    area.floorOrBuilding!.isNotEmpty)
                                  _chip(
                                    area.floorOrBuilding!,
                                    AppTheme.oceanWater,
                                  ),
                                _chip('Info Ruangan (Baca Saja)', Colors.grey.shade700),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (area.description != null &&
                      area.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const Text(
                      'Keterangan Ruangan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.lightBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Text(
                        area.description!,
                        style: const TextStyle(fontSize: 13.5, height: 1.4),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  const Text(
                    'Status Kebersihan Terakhir',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (last == null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Text(
                        'Belum ada riwayat pembersihan selesai untuk ruangan ini.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    )
                  else
                    _buildLastLogCard(context, last),
                  if (result.subAreas.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Sub-Area',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...result.subAreas.map((sub) {
                      final meta = _statusMeta(sub.lastCleaning?.status ?? '');
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.lightBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sub.area.name,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (sub.lastCleaning?.completedAt != null)
                                    Text(
                                      sub.lastCleaning!.completedAt!,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            _chip(meta.label, meta.color),
                          ],
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (canOpenMonitor) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              context.push('/cleaning/monitor');
                            },
                            icon: const Icon(Icons.fact_check_outlined, size: 18),
                            label: const Text('Monitoring OB'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.oceanWater,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Tutup'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLastLogCard(BuildContext context, dynamic last) {
    final meta = _statusMeta(last.status);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: meta.color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: meta.color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _chip(meta.label, meta.color),
              const Spacer(),
              Text(
                'Durasi: ${last.formattedDuration}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _infoRow('Petugas OB', last.obName ?? '-'),
          _infoRow('Jadwal', last.schedule?.title ?? '-'),
          _infoRow('Scan Masuk', last.scannedAt ?? '-'),
          _infoRow('Selesai', last.completedAt ?? '-'),
          if (last.notes != null && last.notes!.trim().isNotEmpty)
            _infoRow('Catatan', last.notes!),
          if (last.attachments.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: last.attachments.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (ctx, index) {
                  final att = last.attachments[index];
                  final url = att.url.isNotEmpty
                      ? att.url
                      : CleaningRepository.attachmentUrl(att.id);
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AuthAttachmentImage(
                      imageUrl: url,
                      width: 112,
                      height: 82,
                      fit: BoxFit.cover,
                      onTap: () => showAuthImagePreview(
                        ctx,
                        url: url,
                        title: 'Bukti Kebersihan #${att.id}',
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ),
          const Text(': ', style: TextStyle(fontSize: 12)),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
