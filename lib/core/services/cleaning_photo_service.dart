import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

class CleaningPhotoResult {
  final String path;
  final String fileName;
  final int sizeBytes;
  final int? cleaningTaskId;

  const CleaningPhotoResult({
    required this.path,
    required this.fileName,
    required this.sizeBytes,
    this.cleaningTaskId,
  });
}

/// Pengambilan foto bukti khusus kamera (camera-only) dan kompresi WebP <= 100 KB.
class CleaningPhotoService {
  CleaningPhotoService._();

  static const int maxSidePx = 1024;
  static const int webpQuality = 68;
  static const int targetMaxBytes = 100 * 1024;

  /// Tangga kompresi (sisi terpanjang px, kualitas WebP) dari tajam ke paling ringkas.
  static const List<({int maxSide, int quality})> compressionSteps = [
    (maxSide: 1024, quality: 68),
    (maxSide: 1024, quality: 56),
    (maxSide: 1024, quality: 45),
    (maxSide: 854, quality: 52),
    (maxSide: 854, quality: 40),
    (maxSide: 720, quality: 46),
    (maxSide: 720, quality: 34),
    (maxSide: 640, quality: 30),
  ];

  static final Random _secureRandom = Random.secure();

  /// Menjalankan kompresi bertahap hingga ukuran file <= [maxBytes] atau
  /// memilih hasil terkecil bila semua langkah masih di atas batas.
  static Future<({int sizeBytes, int width, int height, int quality, int attempts})>
      compressToTargetSize({
    required int sourceWidth,
    required int sourceHeight,
    required Future<int?> Function(int width, int height, int quality) encode,
    int maxBytes = targetMaxBytes,
    List<({int maxSide, int quality})> steps = compressionSteps,
  }) async {
    int? bestSize;
    int bestWidth = 0;
    int bestHeight = 0;
    int bestQuality = 0;
    int attempts = 0;

    for (final step in steps) {
      final bounds = computeResizeBounds(
        sourceWidth,
        sourceHeight,
        maxSide: step.maxSide,
      );
      attempts++;
      final size = await encode(bounds.width, bounds.height, step.quality);
      if (size == null) continue;

      if (bestSize == null || size < bestSize) {
        bestSize = size;
        bestWidth = bounds.width;
        bestHeight = bounds.height;
        bestQuality = step.quality;
      }

      if (size <= maxBytes) {
        break;
      }
    }

    if (bestSize == null) {
      throw Exception('Gagal mengompresi foto bukti ke format WebP.');
    }

    return (
      sizeBytes: bestSize,
      width: bestWidth,
      height: bestHeight,
      quality: bestQuality,
      attempts: attempts,
    );
  }

  /// Menghitung dimensi target proporsional dengan sisi terpanjang <= [maxSide].
  /// Tidak pernah memperbesar gambar yang sudah lebih kecil dari [maxSide].
  static ({int width, int height}) computeResizeBounds(
    int width,
    int height, {
    int maxSide = maxSidePx,
  }) {
    if (width <= 0 || height <= 0) {
      return (width: maxSide, height: maxSide);
    }

    final longest = width >= height ? width : height;
    if (longest <= maxSide) {
      return (width: width, height: height);
    }

    final scale = maxSide / longest;
    final targetW = max(1, (width * scale).round());
    final targetH = max(1, (height * scale).round());
    return (width: targetW, height: targetH);
  }

  /// Membuat UUID v4 dari Random.secure() tanpa dependensi tambahan.
  static String generateUuidV4() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  /// Format waktu `YYYY-MM-DD HH:MM:SS` zona waktu Asia/Jakarta (UTC+7).
  static String formatJakartaDateTime([DateTime? instant]) {
    final jakarta = (instant ?? DateTime.now()).toUtc().add(const Duration(hours: 7));
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${jakarta.year}-${pad(jakarta.month)}-${pad(jakarta.day)} '
        '${pad(jakarta.hour)}:${pad(jakarta.minute)}:${pad(jakarta.second)}';
  }

  /// Mengekstrak UUID token dari isi QR mentah (`<uuid>` atau `haloapu-cleaning:<uuid>`).
  static String? extractQrToken(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final candidate = trimmed.toLowerCase().startsWith('haloapu-cleaning:')
        ? trimmed.substring('haloapu-cleaning:'.length).trim()
        : trimmed;

    final uuidRegex = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return uuidRegex.hasMatch(candidate) ? candidate.toLowerCase() : null;
  }

  /// Membuka kamera secara eksklusif (tanpa opsi galeri) dan mengompresi hasil ke WebP.
  static Future<CleaningPhotoResult?> captureAndCompressWebp({
    int? cleaningTaskId,
  }) async {
    final picker = ImagePicker();
    final captured = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
      preferredCameraDevice: CameraDevice.rear,
    );

    if (captured == null) return null;

    final rawBytes = await File(captured.path).readAsBytes();
    int sourceWidth = maxSidePx;
    int sourceHeight = maxSidePx;

    try {
      final decoded = await decodeImageFromList(rawBytes);
      sourceWidth = decoded.width;
      sourceHeight = decoded.height;
      decoded.dispose();
    } catch (e) {
      debugPrint('CleaningPhotoService decode dimensions warning: $e');
    }

    final tempDir = await getTemporaryDirectory();
    final fileName = 'cleaning_${generateUuidV4()}.webp';
    final targetPath = '${tempDir.path}${Platform.pathSeparator}$fileName';
    final candidatePath = '${tempDir.path}${Platform.pathSeparator}tmp_$fileName';

    int? smallestBytes;
    final result = await compressToTargetSize(
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
      encode: (width, height, quality) async {
        final compressed = await FlutterImageCompress.compressAndGetFile(
          captured.path,
          candidatePath,
          format: CompressFormat.webp,
          quality: quality,
          minWidth: width,
          minHeight: height,
          keepExif: false,
        );
        if (compressed == null) return null;

        final candidateFile = File(compressed.path);
        final bytes = await candidateFile.length();

        if (smallestBytes == null || bytes < smallestBytes!) {
          smallestBytes = bytes;
          final targetFile = File(targetPath);
          if (await targetFile.exists()) {
            await targetFile.delete();
          }
          await candidateFile.rename(targetPath);
        } else {
          try {
            if (await candidateFile.exists()) {
              await candidateFile.delete();
            }
          } catch (_) {}
        }

        return bytes;
      },
    );

    final outFile = File(targetPath);
    // Bersihkan file kamera mentah & kandidat sementara agar storage perangkat tetap lega.
    for (final path in [captured.path, candidatePath]) {
      try {
        if (path != outFile.path) {
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
        }
      } catch (_) {}
    }

    return CleaningPhotoResult(
      path: outFile.path,
      fileName: fileName,
      sizeBytes: result.sizeBytes,
      cleaningTaskId: cleaningTaskId,
    );
  }
}
