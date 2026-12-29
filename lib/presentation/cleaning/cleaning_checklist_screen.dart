import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/cleaning_photo_service.dart';
import 'package:halo_apu_mobile/core/services/pending_cleaning_service.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/data/repositories/cleaning_repository.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_schedule_model.dart';
import 'package:halo_apu_mobile/presentation/cleaning/providers/cleaning_provider.dart';

class CleaningChecklistScreen extends ConsumerStatefulWidget {
  final CleaningScanResult scanResult;

  const CleaningChecklistScreen({
    super.key,
    required this.scanResult,
  });

  @override
  ConsumerState<CleaningChecklistScreen> createState() =>
      _CleaningChecklistScreenState();
}

class _CleaningChecklistScreenState
    extends ConsumerState<CleaningChecklistScreen> {
  late CleaningScheduleModel? _selectedSchedule;
  late String _scannedAt;
  late DateTime _startedInstant;
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  final Map<int, bool> _checked = {};
  final Map<int, String> _checkedAt = {};
  final List<CleaningPhotoResult> _photos = [];
  final TextEditingController _notesController = TextEditingController();

  bool _isCapturingPhoto = false;
  bool _isSubmitting = false;

  int get _maxPhotos => _selectedSchedule?.tasks.length ?? 0;

  @override
  void initState() {
    super.initState();
    _selectedSchedule = widget.scanResult.selectedSchedule ??
        (widget.scanResult.activeSchedules.length == 1
            ? widget.scanResult.activeSchedules.first
            : null);

    _scannedAt = widget.scanResult.activeLog?.scannedAt ??
        CleaningPhotoService.formatJakartaDateTime();
    _startedInstant = _parseStartedInstant(_scannedAt);

    final existingItems = widget.scanResult.activeLog?.items ?? const [];
    for (final item in existingItems) {
      if (item.isChecked) {
        _checked[item.cleaningTaskId] = true;
        if (item.checkedAt != null) {
          _checkedAt[item.cleaningTaskId] = item.checkedAt!;
        }
      }
    }

    _updateElapsed();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(_updateElapsed);
      }
    });
  }

  DateTime _parseStartedInstant(String formatted) {
    final normalized = formatted.trim().replaceFirst(' ', 'T');
    final parsed = DateTime.tryParse('$normalized+07:00');
    return parsed ?? DateTime.now();
  }

  void _updateElapsed() {
    final diff = DateTime.now().difference(_startedInstant);
    _elapsed = diff.isNegative ? Duration.zero : diff;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _notesController.dispose();
    super.dispose();
  }

  String get _elapsedLabel {
    final h = _elapsed.inHours;
    final m = _elapsed.inMinutes.remainder(60);
    final s = _elapsed.inSeconds.remainder(60);
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(h)}:${pad(m)}:${pad(s)}';
  }

  void _toggleTask(int taskId, bool value) {
    setState(() {
      _checked[taskId] = value;
      if (value) {
        _checkedAt[taskId] = CleaningPhotoService.formatJakartaDateTime();
      } else {
        _checkedAt.remove(taskId);
      }
    });
  }

  Future<void> _capturePhoto() async {
    if (_isCapturingPhoto || _photos.length >= _maxPhotos) return;
    setState(() => _isCapturingPhoto = true);

    try {
      final result = await CleaningPhotoService.captureAndCompressWebp();
      if (result != null && mounted) {
        setState(() => _photos.add(result));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.danger,
            content: Text('Gagal mengambil foto: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturingPhoto = false);
    }
  }

  void _removePhoto(int index) {
    setState(() {
      _photos.removeAt(index);
    });
  }

  Future<void> _submit() async {
    final schedule = _selectedSchedule;
    if (schedule == null || _isSubmitting) return;

    setState(() => _isSubmitting = true);

    final completedAt = CleaningPhotoService.formatJakartaDateTime();
    final scheduledDate = completedAt.substring(0, 10);
    final clientSubmissionId = CleaningPhotoService.generateUuidV4();

    final itemsPayload = schedule.tasks.map((task) {
      final checked = _checked[task.id] == true;
      return {
        'cleaning_task_id': task.id,
        'is_checked': checked,
        'checked_at': checked ? (_checkedAt[task.id] ?? completedAt) : null,
      };
    }).toList();

    final photosPayload = _photos
        .map((p) => (
              path: p.path,
              fileName: p.fileName,
              cleaningTaskId: p.cleaningTaskId,
            ))
        .toList();

    final isOnline = NetworkStatus.isOnline;

    if (!isOnline) {
      await _queueOffline(
        clientSubmissionId: clientSubmissionId,
        schedule: schedule,
        scheduledDate: scheduledDate,
        completedAt: completedAt,
        itemsPayload: itemsPayload,
        photosPayload: photosPayload,
      );
      return;
    }

    final repo = ref.read(cleaningRepositoryProvider);
    final res = await repo.submitChecklist(
      cleaningAreaId: widget.scanResult.area.id,
      cleaningScheduleId: schedule.id,
      scheduledDate: scheduledDate,
      clientSubmissionId: clientSubmissionId,
      scannedAt: _scannedAt,
      completedAt: completedAt,
      isOfflineSubmission: false,
      notes: _notesController.text,
      items: itemsPayload,
      photos: photosPayload,
    );

    if (!mounted) return;

    if (res['success'] == true) {
      setState(() => _isSubmitting = false);
      ref.invalidate(cleaningTodayProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppTheme.success,
          content: Text(
            res['message']?.toString() ?? 'Checklist kebersihan terkirim.',
          ),
        ),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/dashboard/admin');
      }
      return;
    }

    if (res['isRetryable'] == true) {
      await _queueOffline(
        clientSubmissionId: clientSubmissionId,
        schedule: schedule,
        scheduledDate: scheduledDate,
        completedAt: completedAt,
        itemsPayload: itemsPayload,
        photosPayload: photosPayload,
        errorMessage: res['message']?.toString(),
      );
      return;
    }

    setState(() => _isSubmitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.danger,
        content: Text(
          res['message']?.toString() ?? 'Gagal mengirim hasil kebersihan.',
        ),
      ),
    );
  }

  Future<void> _queueOffline({
    required String clientSubmissionId,
    required CleaningScheduleModel schedule,
    required String scheduledDate,
    required String completedAt,
    required List<Map<String, dynamic>> itemsPayload,
    required List<({String path, String fileName, int? cleaningTaskId})>
        photosPayload,
    String? errorMessage,
  }) async {
    await PendingCleaningService().enqueue(
      clientSubmissionId: clientSubmissionId,
      cleaningAreaId: widget.scanResult.area.id,
      cleaningScheduleId: schedule.id,
      areaName: widget.scanResult.area.fullName,
      scheduleTitle: schedule.title,
      scheduledDate: scheduledDate,
      scannedAt: _scannedAt,
      completedAt: completedAt,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      items: itemsPayload,
      photos: photosPayload,
      lastError: errorMessage,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.warning,
        content: Text(
          'Disimpan di antrean offline. Data akan terkirim otomatis saat terhubung.',
        ),
      ),
    );
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/dashboard/admin');
    }
  }

  void _reportDamage() {
    final area = widget.scanResult.area;
    final contextLabel = [
      area.fullName,
      if (area.floorOrBuilding != null && area.floorOrBuilding!.isNotEmpty)
        area.floorOrBuilding!,
    ].join(' - ');

    context.push('/tickets/create', extra: {
      'initialLocationNote': contextLabel,
    });
  }

  @override
  Widget build(BuildContext context) {
    final area = widget.scanResult.area;
    final schedule = _selectedSchedule;
    final photoLimitReached = _photos.length >= _maxPhotos;

    return Scaffold(
      backgroundColor: AppTheme.lightBg,
      appBar: AppBar(
        title: const Text('Checklist Kebersihan'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        actions: [
          TextButton.icon(
            onPressed: _reportDamage,
            icon: const Icon(Icons.report_problem_outlined, size: 18),
            label: const Text('Lapor'),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
          ),
        ],
      ),
      body: schedule == null
          ? _buildSchedulePicker(area)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              children: [
                _buildHeaderCard(area, schedule),
                const SizedBox(height: 16),
                _buildTasksCard(schedule),
                const SizedBox(height: 16),
                _buildPhotosCard(photoLimitReached),
                const SizedBox(height: 16),
                _buildNotesCard(),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _reportDamage,
                  icon: const Icon(Icons.build_outlined, size: 18),
                  label: const Text('Laporkan Kerusakan Ruangan'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.danger,
                    side: BorderSide(color: AppTheme.danger.withValues(alpha: 0.4)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: schedule == null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded),
                  label: Text(
                    _isSubmitting ? 'Mengirim...' : 'Selesai & Kirim',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.oceanWater,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildSchedulePicker(CleaningAreaModel area) {
    final schedules = widget.scanResult.activeSchedules;

    if (schedules.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.event_busy_rounded, size: 54, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                'Tidak ada jadwal aktif hari ini untuk ${area.fullName}.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _reportDamage,
                icon: const Icon(Icons.report_problem_outlined),
                label: const Text('Laporkan Kerusakan Ruangan'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Pilih jadwal untuk ${area.fullName}:',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ...schedules.map((s) {
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              title: Text(s.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${s.shortWindow} · ${s.tasks.length} tugas'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                setState(() {
                  _selectedSchedule = s;
                  _scannedAt = CleaningPhotoService.formatJakartaDateTime();
                  _startedInstant = _parseStartedInstant(_scannedAt);
                });
              },
            ),
          );
        }),
      ],
    );
  }

  Widget _buildHeaderCard(
    CleaningAreaModel area,
    CleaningScheduleModel schedule,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.brilliantBlue.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (area.parentName != null && area.parentName!.isNotEmpty)
            Text(
              area.parentName!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 12,
              ),
            ),
          Text(
            area.name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${schedule.title} · ${schedule.shortWindow}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Durasi Berjalan',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 10.5,
                      ),
                    ),
                    Text(
                      _elapsedLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Scan Masuk',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 10.5,
                      ),
                    ),
                    Text(
                      _scannedAt.length >= 19
                          ? _scannedAt.substring(11, 19)
                          : _scannedAt,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTasksCard(CleaningScheduleModel schedule) {
    final checkedCount =
        schedule.tasks.where((t) => _checked[t.id] == true).length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Daftar Tugas',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                '$checkedCount / ${schedule.tasks.length} selesai',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.oceanWater,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...schedule.tasks.map((task) {
            final isChecked = _checked[task.id] == true;
            final timeStr = _checkedAt[task.id];
            return Material(
              color: Colors.transparent,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppTheme.oceanWater,
                value: isChecked,
                onChanged: (val) => _toggleTask(task.id, val == true),
                title: Text(
                  task.name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    decoration: isChecked ? TextDecoration.lineThrough : null,
                    color: isChecked ? Colors.grey.shade600 : Colors.black87,
                  ),
                ),
                subtitle: (timeStr != null && isChecked)
                    ? Text(
                        'Dicentang pukul ${timeStr.length >= 19 ? timeStr.substring(11, 19) : timeStr}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.success,
                        ),
                      )
                    : (task.description != null && task.description!.isNotEmpty
                        ? Text(
                            task.description!,
                            style: const TextStyle(fontSize: 12),
                          )
                        : null),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildPhotosCard(bool limitReached) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Foto Bukti (Kamera)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: (limitReached ? AppTheme.warning : AppTheme.oceanWater)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_photos.length} / $_maxPhotos maks',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: limitReached ? AppTheme.warning : AppTheme.oceanWater,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Opsional (0 foto diperbolehkan). Otomatis dikompresi WebP <= 100 KB langsung dari kamera.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          if (_photos.isNotEmpty) ...[
            SizedBox(
              height: 88,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _photos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, index) {
                  final photo = _photos[index];
                  return Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(photo.path),
                          width: 88,
                          height: 88,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () => _removePhoto(index),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('cleaning-camera-button'),
              onPressed: (limitReached || _isCapturingPhoto)
                  ? null
                  : _capturePhoto,
              icon: _isCapturingPhoto
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.photo_camera_outlined),
              label: Text(
                limitReached
                    ? 'Batas Maksimal Foto Tercapai'
                    : 'Ambil Foto dari Kamera',
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: _notesController,
        maxLines: 3,
        maxLength: 1000,
        decoration: const InputDecoration(
          labelText: 'Catatan Tambahan (Opsional)',
          hintText: 'Contoh: Sabun cuci tangan di pantry hampir habis.',
          border: OutlineInputBorder(),
        ),
      ),
    );
  }
}
