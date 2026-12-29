import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/services/cleaning_photo_service.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/data/repositories/cleaning_repository.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_log_model.dart';
import 'package:halo_apu_mobile/presentation/cleaning/providers/cleaning_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/auth_attachment_image.dart';

class CleaningMonitorScreen extends ConsumerStatefulWidget {
  const CleaningMonitorScreen({super.key});

  @override
  ConsumerState<CleaningMonitorScreen> createState() =>
      _CleaningMonitorScreenState();
}

class _CleaningMonitorScreenState extends ConsumerState<CleaningMonitorScreen> {
  late String _selectedDate;
  String? _statusFilter;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedDate = CleaningPhotoService.formatJakartaDateTime().substring(0, 10);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static ({String label, Color color}) _statusMeta(String status) {
    switch (status) {
      case 'completed_on_time':
        return (label: 'Tepat Waktu', color: AppTheme.success);
      case 'completed_late':
        return (label: 'Terlambat', color: AppTheme.warning);
      case 'in_progress':
        return (label: 'Berjalan', color: AppTheme.oceanWater);
      case 'missed':
        return (label: 'Terlewat', color: AppTheme.danger);
      default:
        return (label: status, color: Colors.grey);
    }
  }

  Future<void> _pickDate() async {
    final current = DateTime.tryParse(_selectedDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      String pad(int n) => n.toString().padLeft(2, '0');
      setState(() {
        _selectedDate = '${picked.year}-${pad(picked.month)}-${pad(picked.day)}';
      });
    }
  }

  void _showLogDetail(BuildContext context, CleaningLogModel log) {
    final meta = _statusMeta(log.status);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                log.area?.fullName ?? '-',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${log.schedule?.title ?? '-'} · ${log.scheduledDate ?? ''}',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: meta.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  meta.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: meta.color,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _detailRow('Petugas OB', log.obName ?? '-'),
              _detailRow('Scan Masuk', log.scannedAt ?? '-'),
              _detailRow('Selesai', log.completedAt ?? '-'),
              _detailRow('Durasi', log.formattedDuration),
              if (log.isOfflineSubmission)
                _detailRow('Sinkronisasi', 'Offline Sync (${log.syncedAt ?? '-'})'),
              if (log.notes != null && log.notes!.isNotEmpty)
                _detailRow('Catatan', log.notes!),
              if (log.items.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Checklist Tugas',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ...log.items.map((item) => Material(
                      color: Colors.transparent,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          item.isChecked
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: item.isChecked ? AppTheme.success : Colors.grey,
                          size: 20,
                        ),
                        title: Text(item.name ?? 'Tugas #${item.cleaningTaskId}'),
                        trailing: Text(
                          item.checkedAt != null && item.checkedAt!.length >= 19
                              ? item.checkedAt!.substring(11, 19)
                              : '-',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    )),
              ],
              if (log.attachments.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Foto Bukti (${log.attachments.length})',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: log.attachments.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (ctx, i) {
                      final att = log.attachments[i];
                      final url = att.url.isNotEmpty
                          ? att.url
                          : CleaningRepository.attachmentUrl(att.id);
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AuthAttachmentImage(
                          imageUrl: url,
                          width: 120,
                          height: 92,
                          fit: BoxFit.cover,
                          onTap: () => showAuthImagePreview(
                            ctx,
                            url: url,
                            title: 'Foto Bukti #${att.id}',
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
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
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = (
      date: _selectedDate,
      status: _statusFilter,
      search: _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
    );
    final monitorAsync = ref.watch(cleaningMonitorProvider(filter));

    return Scaffold(
      backgroundColor: AppTheme.lightBg,
      appBar: AppBar(
        title: const Text('Monitoring OB'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Scan QR Ruangan',
            onPressed: () => context.push('/cleaning/scan'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text(_selectedDate),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onSubmitted: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Cari ruangan / OB...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip('Semua', null),
                      _filterChip('Tepat Waktu', 'completed_on_time'),
                      _filterChip('Terlambat', 'completed_late'),
                      _filterChip('Berjalan', 'in_progress'),
                      _filterChip('Terlewat', 'missed'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: monitorAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    err.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.danger),
                  ),
                ),
              ),
              data: (data) => RefreshIndicator(
                color: AppTheme.oceanWater,
                onRefresh: () async =>
                    ref.invalidate(cleaningMonitorProvider(filter)),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    Row(
                      children: [
                        _kpi('Total', data.summary.total, AppTheme.oceanWater),
                        const SizedBox(width: 8),
                        _kpi('Tepat', data.summary.completedOnTime, AppTheme.success),
                        const SizedBox(width: 8),
                        _kpi('Telat', data.summary.completedLate, AppTheme.warning),
                        const SizedBox(width: 8),
                        _kpi('Lewat', data.summary.missed, AppTheme.danger),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (data.items.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          'Belum ada log kebersihan pada tanggal $_selectedDate.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      )
                    else
                      ...data.items.map((log) {
                        final meta = _statusMeta(log.status);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _showLogDetail(context, log),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          log.area?.fullName ?? '-',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${log.schedule?.title ?? '-'} · OB: ${log.obName ?? '-'}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade700,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          log.photosCount > 0
                                              ? 'Durasi ${log.formattedDuration} · ${log.photosCount} foto'
                                              : 'Durasi ${log.formattedDuration}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: meta.color.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      meta.label,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: meta.color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String? status) {
    final selected = _statusFilter == status;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _statusFilter = status),
      ),
    );
  }

  Widget _kpi(String label, int value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}
