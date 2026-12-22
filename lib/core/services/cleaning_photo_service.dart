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

/// Pengambilan foto bukti khusus kamera (camera-only) dan kompresi WebP <= 1280px.
class CleaningPhotoService {
  CleaningPhotoService._();

  static const int maxSidePx = 1280;
  static const int webpQuality = 72;

  static final Random _secureRandom = Random.secure();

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
    int minW = maxSidePx;
    int minH = maxSidePx;

    try {
      final decoded = await decodeImageFromList(rawBytes);
      final bounds = computeResizeBounds(decoded.width, decoded.height);
      minW = bounds.width;
      minH = bounds.height;
      decoded.dispose();
    } catch (e) {
      debugPrint('CleaningPhotoService decode dimensions warning: $e');
    }

    final tempDir = await getTemporaryDirectory();
    final fileName = 'cleaning_${generateUuidV4()}.webp';
    final targetPath = '${tempDir.path}${Platform.pathSeparator}$fileName';

    final compressed = await FlutterImageCompress.compressAndGetFile(
      captured.path,
      targetPath,
      format: CompressFormat.webp,
      quality: webpQuality,
      minWidth: minW,
      minHeight: minH,
      keepExif: false,
    );

    if (compressed == null) {
      throw Exception('Gagal mengompresi foto bukti ke format WebP.');
    }

    final outFile = File(compressed.path);
    final sizeBytes = await outFile.length();

    // Bersihkan file kamera mentah agar storage perangkat tetap lega.
    try {
      final rawFile = File(captured.path);
      if (rawFile.path != outFile.path && await rawFile.exists()) {
        await rawFile.delete();
      }
    } catch (_) {}

    return CleaningPhotoResult(
      path: outFile.path,
      fileName: fileName,
      sizeBytes: sizeBytes,
      cleaningTaskId: cleaningTaskId,
    );
  }
}
