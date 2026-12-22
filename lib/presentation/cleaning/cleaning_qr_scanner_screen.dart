import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/services/cleaning_photo_service.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/data/repositories/cleaning_repository.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/presentation/cleaning/cleaning_room_info_sheet.dart';
import 'package:halo_apu_mobile/presentation/profile/providers/user_profile_provider.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class CleaningQrScannerScreen extends ConsumerStatefulWidget {
  const CleaningQrScannerScreen({super.key});

  @override
  ConsumerState<CleaningQrScannerScreen> createState() =>
      _CleaningQrScannerScreenState();
}

class _CleaningQrScannerScreenState
    extends ConsumerState<CleaningQrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  bool _isProcessing = false;
  bool _torchOn = false;
  String? _statusMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return;

    final rawValue = capture.barcodes
        .map((b) => b.rawValue)
        .firstWhere((v) => v != null && v.trim().isNotEmpty, orElse: () => null);
    if (rawValue == null) return;

    final token = CleaningPhotoService.extractQrToken(rawValue);
    if (token == null) {
      _showFeedback('QR Code bukan stiker ruangan HaloAPU yang valid.');
      return;
    }

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Memeriksa QR Code ruangan...';
    });

    await _controller.stop();

    final repo = ref.read(cleaningRepositoryProvider);
    final res = await repo.scanQr(token);

    if (!mounted) return;

    if (res['success'] == true && res['data'] is CleaningScanResult) {
      final scanResult = res['data'] as CleaningScanResult;
      if (scanResult.isChecklistMode) {
        setState(() {
          _isProcessing = false;
          _statusMessage = null;
        });
        await context.push('/cleaning/checklist', extra: scanResult);
        if (mounted) {
          await _controller.start();
        }
        return;
      }

      final profile = ref.read(adminProfileProvider);
      setState(() {
        _isProcessing = false;
        _statusMessage = null;
      });
      await CleaningRoomInfoSheet.show(
        context,
        result: scanResult,
        canOpenMonitor: profile.isObReport,
      );
      if (mounted) {
        await _controller.start();
      }
      return;
    }

    _showFeedback(
      res['message']?.toString() ?? 'QR Code tidak dikenali atau akses ditolak.',
    );
    setState(() {
      _isProcessing = false;
      _statusMessage = null;
    });
    await _controller.start();
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.danger,
        content: Text(message),
      ),
    );
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (mounted) setState(() => _torchOn = !_torchOn);
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    try {
      await _controller.switchCamera();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(adminProfileProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scan QR Ruangan'),
        actions: [
          if (profile.isObReport)
            IconButton(
              tooltip: 'Monitoring OB',
              onPressed: () => context.push('/cleaning/monitor'),
              icon: const Icon(Icons.fact_check_outlined),
            ),
          IconButton(
            tooltip: _torchOn ? 'Matikan Flash' : 'Nyalakan Flash',
            onPressed: _toggleTorch,
            icon: Icon(
              _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Ganti Kamera',
            onPressed: _switchCamera,
            icon: const Icon(Icons.cameraswitch_rounded),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_off_outlined,
                      size: 56,
                      color: Colors.white70,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Kamera tidak dapat diakses. Pastikan izin kamera telah diaktifkan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 15),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => context.pop(),
                      child: const Text('Kembali'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 248,
                height: 248,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: AppTheme.oceanWater,
                    width: 3,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 44,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(16),
              ),
              child: _isProcessing
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _statusMessage ?? 'Memproses...',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    )
                  : Text(
                      profile.isOb
                          ? 'Arahkan kamera ke stiker QR ruangan untuk mulai checklist kebersihan.'
                          : 'Arahkan kamera ke stiker QR ruangan untuk melihat keterangan & status kebersihan terakhir.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
