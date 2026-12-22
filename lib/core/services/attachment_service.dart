import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import '../storage/secure_storage_helper.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../config/api_config.dart';
import '../theme/app_theme.dart';
import 'session_manager.dart';

class PickedAttachmentsResult {
  final List<XFile> files;
  final String? warning;

  const PickedAttachmentsResult({
    required this.files,
    this.warning,
  });
}

class AttachmentService {
  AttachmentService._();

  static const int maxAttachmentCount = 3;
  static const int maxAttachmentBytes = 3 * 1024 * 1024;
  static const List<String> allowedImageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
  ];
  static const List<String> allowedDocumentExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'csv',
    'rtf',
    'odt',
    'ods',
    'odp',
    'zip',
  ];
  static const String supportedFormatsSummary =
      'PDF, Word, Excel, PPT, Gambar, CSV, ZIP';

  static const Map<String, String> _extensionToMime = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx':
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'csv': 'text/csv',
    'txt': 'text/plain',
    'rtf': 'application/rtf',
    'odt': 'application/vnd.oasis.opendocument.text',
    'ods': 'application/vnd.oasis.opendocument.spreadsheet',
    'odp': 'application/vnd.oasis.opendocument.presentation',
    'zip': 'application/zip',
  };

  static const Map<String, String> _mimeToExtension = {
    'image/jpeg': 'jpg',
    'image/pjpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'image/gif': 'gif',
    'application/pdf': 'pdf',
    'application/x-pdf': 'pdf',
    'application/msword': 'doc',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
        'docx',
    'application/vnd.ms-excel': 'xls',
    'application/msexcel': 'xls',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet':
        'xlsx',
    'application/vnd.ms-powerpoint': 'ppt',
    'application/mspowerpoint': 'ppt',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation':
        'pptx',
    'text/csv': 'csv',
    'application/csv': 'csv',
    'text/comma-separated-values': 'csv',
    'text/plain': 'txt',
    'application/rtf': 'rtf',
    'text/rtf': 'rtf',
    'application/vnd.oasis.opendocument.text': 'odt',
    'application/vnd.oasis.opendocument.spreadsheet': 'ods',
    'application/vnd.oasis.opendocument.presentation': 'odp',
    'application/zip': 'zip',
    'application/x-zip-compressed': 'zip',
  };

  static String? _cachedToken;
  static final Set<String> _downloadedTempFiles = <String>{};
  static Future<void>? _pendingTempCleanup;

  @visibleForTesting
  static void trackTempFileForTesting(String path) {
    _downloadedTempFiles.add(path);
  }

  @visibleForTesting
  static Set<String> get trackedTempFilesForTesting =>
      Set<String>.unmodifiable(_downloadedTempFiles);

  /// Mengambil token autentikasi yang tersimpan di memori secara sinkron jika tersedia.
  static String? get cachedToken => _cachedToken;

  /// Menyimpan token autentikasi ke cache memori.
  static void setCachedToken(String? token) {
    _cachedToken = token;
  }

  /// Mengambil token autentikasi dari memori (jika ada) atau secure storage.
  static Future<String?> getAuthToken({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedToken != null && _cachedToken!.isNotEmpty) {
      return _cachedToken;
    }
    try {
      _cachedToken = await SafeSecureStorage.read('auth_token');
    } catch (_) {
      _cachedToken = null;
    }
    return _cachedToken;
  }

  static Map<String, String>? bearerHeaders(Uri uri, String? token) {
    if (!ApiConfig.isTrustedOrigin(uri) || token == null || token.isEmpty) {
      return null;
    }
    return {'Authorization': 'Bearer $token'};
  }

  static Future<Uint8List> fetchPrivateImage(Uri uri) async {
    if (!ApiConfig.isTrustedOrigin(uri)) {
      throw StateError('URL lampiran tidak tepercaya.');
    }

    final token = await getAuthToken();
    final headers = bearerHeaders(uri, token);
    if (headers == null) throw StateError('Sesi tidak tersedia.');

    final client = http.Client();
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers.addAll(headers);
      final response = await client.send(request).timeout(const Duration(seconds: 20));
      if (response.statusCode == 401) {
        await SessionManager.handleHttpUnauthorized(
          path: uri.path,
          authorizationHeader: headers['Authorization'],
        );
      }
      if (response.statusCode != 200) {
        throw StateError('Gambar tidak dapat dimuat.');
      }
      return await response.stream.toBytes().timeout(const Duration(seconds: 20));
    } finally {
      client.close();
    }
  }

  /// Menghapus cache token di memori sekaligus file lampiran sementara (best-effort).
  static void clearTokenCache() {
    _cachedToken = null;
    unawaited(clearDownloadedTempFiles());
  }

  /// Menghapus semua file lampiran sementara yang pernah diunduh di sesi ini.
  static Future<void> clearDownloadedTempFiles() async {
    if (_pendingTempCleanup != null) {
      await _pendingTempCleanup;
    }
    if (_downloadedTempFiles.isEmpty) return;

    final paths = _downloadedTempFiles.toList();
    _downloadedTempFiles.clear();

    final future = () async {
      for (final path in paths) {
        try {
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {}
      }
    }();
    _pendingTempCleanup = future;
    try {
      await future;
    } finally {
      if (identical(_pendingTempCleanup, future)) {
        _pendingTempCleanup = null;
      }
    }
  }

  /// Membersihkan prefix path 'storage/', 'public/', dan '/' berulang.
  static String _cleanPath(String p) {
    var s = p.trim();
    bool changed = true;
    while (changed && s.isNotEmpty) {
      changed = false;
      if (s.startsWith('/')) {
        s = s.substring(1).trim();
        changed = true;
      }
      if (s.startsWith('storage/')) {
        s = s.substring('storage/'.length).trim();
        changed = true;
      }
      if (s.startsWith('public/')) {
        s = s.substring('public/'.length).trim();
        changed = true;
      }
    }
    return s;
  }

  /// Menyelesaikan attachment (String atau Map) menjadi endpoint serve URL lengkap.
  static String resolveAttachmentUrl(dynamic attachment) {
    if (attachment == null) return '';

    String raw = '';
    if (attachment is String) {
      raw = attachment.trim();
    } else if (attachment is Map) {
      final dynamic pathVal =
          attachment['path'] ?? attachment['file_path'] ?? attachment['url'];
      if (pathVal != null) {
        raw = pathVal.toString().trim();
      }
    }

    if (raw.isEmpty) return '';

    final baseUrl = ApiConfig.baseUrl.endsWith('/')
        ? ApiConfig.baseUrl.substring(0, ApiConfig.baseUrl.length - 1)
        : ApiConfig.baseUrl;

    final isFullUrl = raw.startsWith('http://') || raw.startsWith('https://');

    if (isFullUrl) {
      if (raw.contains('/admin/cleaning/attachments/')) {
        return raw;
      }

      if (raw.contains('/attachments/serve') ||
          raw.contains('attachments/serve')) {
        final uri = Uri.tryParse(raw);
        String pathParam = uri?.queryParameters['path'] ?? '';
        if (pathParam.isEmpty) {
          if (raw.contains('?path=')) {
            pathParam = raw.split('?path=').last.split('&').first;
          } else if (raw.contains('/attachments/serve/')) {
            pathParam = raw.split('/attachments/serve/').last;
          }
        }
        if (pathParam.contains('%')) {
          try {
            pathParam = Uri.decodeComponent(pathParam);
          } catch (_) {}
        }
        final clean = _cleanPath(pathParam.isNotEmpty ? pathParam : raw);
        if (clean.isEmpty) return raw;
        return '$baseUrl/attachments/serve?path=$clean';
      }

      if (raw.contains('/storage/')) {
        final pathAfterStorage = raw.split('/storage/').last;
        final clean = _cleanPath(pathAfterStorage);
        if (clean.isEmpty) return raw;
        return '$baseUrl/attachments/serve?path=$clean';
      }

      if (raw.contains('/avatars/')) {
        final pathAfterAvatars = 'avatars/${raw.split('/avatars/').last}';
        final clean = _cleanPath(pathAfterAvatars);
        if (clean.isNotEmpty) {
          return '$baseUrl/attachments/serve?path=$clean';
        }
      }

      return raw;
    }

    if (raw.contains('/admin/cleaning/attachments/')) {
      final path = raw.startsWith('/') ? raw : '/$raw';
      if (path.startsWith('/api/')) {
        final origin = baseUrl.endsWith('/api')
            ? baseUrl.substring(0, baseUrl.length - 4)
            : baseUrl;
        return '$origin$path';
      }
      return '$baseUrl$path';
    }

    if (raw.contains('/attachments/serve') ||
        raw.contains('attachments/serve')) {
      final uri = Uri.tryParse(
          raw.startsWith('/') ? 'http://dummy$raw' : 'http://dummy/$raw');
      String pathParam = uri?.queryParameters['path'] ?? '';
      if (pathParam.isEmpty && raw.contains('?path=')) {
        pathParam = raw.split('?path=').last.split('&').first;
      }
      final clean = _cleanPath(pathParam.isNotEmpty ? pathParam : raw);
      if (clean.isEmpty) return '';
      return '$baseUrl/attachments/serve?path=$clean';
    }

    final clean = _cleanPath(raw);
    if (clean.isEmpty) return '';
    return '$baseUrl/attachments/serve?path=$clean';
  }

  /// Mengekstrak ekstensi file lowercase tanpa titik (mengabaikan query/fragment).
  static String extractExtension(String fileName) {
    final cleanName =
        fileName.trim().split('?').first.split('#').first.toLowerCase();
    final idx = cleanName.lastIndexOf('.');
    if (idx < 0 || idx + 1 >= cleanName.length) return '';
    return cleanName.substring(idx + 1);
  }

  /// Mengecek apakah ekstensi file diizinkan untuk diunggah.
  static bool isAllowedExtension(String fileName, {bool imagesOnly = false}) {
    final ext = extractExtension(fileName);
    if (ext.isEmpty) return false;
    final allowList =
        imagesOnly ? allowedImageExtensions : allowedDocumentExtensions;
    return allowList.contains(ext);
  }

  /// Menentukan MIME type yang tepat untuk upload multipart (prioritas ekstensi resmi Office/Dokumen).
  static String resolveUploadMimeType(String fileName, List<int> bytes) {
    final ext = extractExtension(fileName);
    if (ext.isNotEmpty) {
      final mapped = _extensionToMime[ext];
      if (mapped != null) return mapped;
    }

    final sniffed = lookupMimeType(fileName, headerBytes: bytes);
    if (sniffed != null && sniffed.isNotEmpty) {
      return sniffed;
    }

    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return 'application/pdf';
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }

    return 'application/octet-stream';
  }

  /// Menormalkan nama file untuk upload agar ekstensi dokumen/gambar selalu terjaga.
  static String normalizeUploadFileName(String rawName, String mimeType) {
    final trimmed = rawName.trim();
    final isPlaceholder =
        trimmed.isEmpty || trimmed == 'attachment' || trimmed == 'image_picker';
    if (!isPlaceholder && trimmed.contains('.')) {
      return trimmed;
    }

    final ext = _mimeToExtension[mimeType.toLowerCase().trim()] ?? '';
    final prefix = mimeType.toLowerCase().startsWith('image/')
        ? 'foto_${DateTime.now().millisecondsSinceEpoch}'
        : 'lampiran_${DateTime.now().millisecondsSinceEpoch}';
    final base = isPlaceholder ? prefix : trimmed;
    if (ext.isEmpty) return base;
    return '$base.$ext';
  }

  /// Membuat [MultipartFile] untuk Dio dari [XFile] dokumen maupun gambar.
  static Future<MultipartFile> createMultipartFile(XFile file) async {
    final bytes = await file.readAsBytes();
    final rawName =
        file.name.trim().isNotEmpty ? file.name.trim() : file.path.split(RegExp(r'[/\\]')).last;
    final mimeType = resolveUploadMimeType(rawName, bytes);
    final fileName = normalizeUploadFileName(rawName, mimeType);
    return MultipartFile.fromBytes(
      bytes,
      filename: fileName,
      contentType: MediaType.parse(mimeType),
    );
  }

  /// Membuka pemilih file sistem (`FileType.any`) agar seluruh dokumen (PDF, Word, Excel, PPT, dll.)
  /// selalu dapat dipilih di semua provider Android, lalu memvalidasi ekstensi dan ukuran di sisi klien.
  static Future<PickedAttachmentsResult> pickDocumentFiles({
    int maxSelectable = maxAttachmentCount,
    bool imagesOnly = false,
  }) async {
    if (maxSelectable <= 0) {
      return const PickedAttachmentsResult(
        files: [],
        warning: 'Maksimal $maxAttachmentCount lampiran.',
      );
    }

    try {
      final result = await FilePicker.pickFiles(
        type: FileType.any,
        allowMultiple: maxSelectable > 1,
        withData: kIsWeb,
      );
      if (result == null || result.files.isEmpty) {
        return const PickedAttachmentsResult(files: []);
      }

      final valid = <XFile>[];
      String? firstIssue;

      for (final pf in result.files) {
        if (valid.length >= maxSelectable) {
          firstIssue ??=
              'Maksimal hanya dapat menambahkan $maxSelectable lampiran lagi.';
          break;
        }

        final name = pf.name.trim();
        XFile? xfile;
        if (pf.path != null && pf.path!.trim().isNotEmpty) {
          xfile = XFile(
            pf.path!,
            name: name.isNotEmpty ? name : null,
          );
        } else if (pf.bytes != null) {
          final fallbackName = name.isNotEmpty ? name : 'lampiran';
          xfile = XFile.fromData(
            pf.bytes!,
            path: fallbackName,
            name: fallbackName,
          );
        }

        if (xfile == null) {
          firstIssue ??= 'Berkas tidak dapat dibaca dari perangkat.';
          continue;
        }

        final resolvedName = xfile.name.trim();
        if (!isAllowedExtension(resolvedName, imagesOnly: imagesOnly)) {
          firstIssue ??= imagesOnly
              ? '$resolvedName: hanya mendukung gambar (JPG, PNG, WEBP).'
              : '$resolvedName: format tidak didukung. Gunakan $supportedFormatsSummary.';
          continue;
        }

        final size = pf.size > 0 ? pf.size : await xfile.length();
        if (size > maxAttachmentBytes) {
          firstIssue ??= '$resolvedName: ukuran file melebihi batas 3 MB.';
          continue;
        }

        valid.add(xfile);
      }

      return PickedAttachmentsResult(files: valid, warning: firstIssue);
    } on PlatformException catch (e) {
      return PickedAttachmentsResult(
        files: const [],
        warning:
            'Gagal membuka pemilih file: ${e.message ?? e.code}',
      );
    } catch (e) {
      return PickedAttachmentsResult(
        files: const [],
        warning: 'Gagal memproses file yang dipilih: $e',
      );
    }
  }

  /// Ikon, warna, dan label singkat berdasarkan tipe file untuk preview & daftar lampiran.
  static ({IconData icon, Color color, Color bgColor, String badge}) fileVisual(
    String fileName, [
    String? mimeType,
  ]) {
    if (isImage(fileName, mimeType)) {
      return (
        icon: Icons.image_rounded,
        color: const Color(0xFF0284C7),
        bgColor: const Color(0xFFE0F2FE),
        badge: 'IMG',
      );
    }

    final ext = extractExtension(fileName);
    final mime = (mimeType ?? '').toLowerCase();

    if (ext == 'pdf' || mime.contains('pdf')) {
      return (
        icon: Icons.picture_as_pdf_rounded,
        color: const Color(0xFFDC2626),
        bgColor: const Color(0xFFFEE2E2),
        badge: 'PDF',
      );
    }
    if (ext == 'doc' ||
        ext == 'docx' ||
        ext == 'odt' ||
        ext == 'rtf' ||
        mime.contains('word') ||
        mime.contains('opendocument.text')) {
      return (
        icon: Icons.description_rounded,
        color: const Color(0xFF2563EB),
        bgColor: const Color(0xFFDBEAFE),
        badge: 'DOC',
      );
    }
    if (ext == 'xls' ||
        ext == 'xlsx' ||
        ext == 'ods' ||
        mime.contains('spreadsheet') ||
        mime.contains('excel')) {
      return (
        icon: Icons.table_chart_rounded,
        color: const Color(0xFF059669),
        bgColor: const Color(0xFFD1FAE5),
        badge: 'XLS',
      );
    }
    if (ext == 'ppt' ||
        ext == 'pptx' ||
        ext == 'odp' ||
        mime.contains('presentation') ||
        mime.contains('powerpoint')) {
      return (
        icon: Icons.slideshow_rounded,
        color: const Color(0xFFEA580C),
        bgColor: const Color(0xFFFFEDD5),
        badge: 'PPT',
      );
    }
    if (ext == 'csv' || mime.contains('csv')) {
      return (
        icon: Icons.grid_on_rounded,
        color: const Color(0xFF0D9488),
        bgColor: const Color(0xFFCCFBF1),
        badge: 'CSV',
      );
    }
    if (ext == 'txt' || mime == 'text/plain') {
      return (
        icon: Icons.article_rounded,
        color: const Color(0xFF475569),
        bgColor: const Color(0xFFF1F5F9),
        badge: 'TXT',
      );
    }
    if (ext == 'zip' || mime.contains('zip')) {
      return (
        icon: Icons.folder_zip_rounded,
        color: const Color(0xFF7C3AED),
        bgColor: const Color(0xFFEDE9FE),
        badge: 'ZIP',
      );
    }

    return (
      icon: Icons.insert_drive_file_rounded,
      color: const Color(0xFFD97706),
      bgColor: const Color(0xFFFEF3C7),
      badge: 'FILE',
    );
  }

  /// Mengecek apakah file merupakan gambar berdasarkan ekstensi atau mimeType.
  static bool isImage(String fileName, [String? mimeType]) {
    if (mimeType != null && mimeType.toLowerCase().startsWith('image/')) {
      return true;
    }
    final cleanName = fileName.split('?').first.split('#').first.toLowerCase();
    const extensions = [
      '.jpg',
      '.jpeg',
      '.png',
      '.gif',
      '.webp',
      '.bmp',
      '.heic'
    ];
    for (final ext in extensions) {
      if (cleanName.endsWith(ext)) {
        return true;
      }
    }
    return false;
  }

  /// Mengunduh file lampiran dengan autentikasi lalu membukanya via OpenFilex.
  static Future<void> downloadAndOpenFile(
    BuildContext context, {
    required String url,
    required String fileName,
  }) async {
    final downloadUrl = (url.startsWith('http://') || url.startsWith('https://'))
        ? url
        : resolveAttachmentUrl(url);

    if (downloadUrl.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('URL lampiran tidak valid'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final safeFileName = fileName.trim().isNotEmpty
        ? fileName.trim().split(RegExp(r'[/\\]')).last
        : 'lampiran_${DateTime.now().millisecondsSinceEpoch}';

    final progressNotifier = ValueNotifier<double?>(null);
    final cancelToken = CancelToken();
    bool isDialogPopped = false;
    BuildContext? dialogContext;

    if (context.mounted) {
      showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) {
          dialogContext = ctx;
          return PopScope(
            canPop: true,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) {
                isDialogPopped = true;
                if (!cancelToken.isCancelled) {
                  cancelToken.cancel('Unduhan dibatalkan');
                }
              }
            },
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text(
                'Mengunduh Lampiran',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              content: ValueListenableBuilder<double?>(
                valueListenable: progressNotifier,
                builder: (context, progress, _) {
                  final percent = progress != null
                      ? (progress * 100).clamp(0, 100).toInt()
                      : null;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        safeFileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: progress,
                        backgroundColor: Colors.grey.shade200,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppTheme.oceanWater,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        percent != null
                            ? '$percent%'
                            : 'Menghubungkan ke server...',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  );
                },
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    cancelToken.cancel('Unduhan dibatalkan');
                    if (!isDialogPopped &&
                        dialogContext != null &&
                        dialogContext!.mounted) {
                      isDialogPopped = true;
                      Navigator.of(dialogContext!).pop();
                    }
                  },
                  child: const Text('Batal'),
                ),
              ],
            ),
          );
        },
      );
    }

    String? token;
    try {
      final uri = Uri.parse(downloadUrl);
      if (ApiConfig.isTrustedOrigin(uri)) token = await getAuthToken();
      final tempDir = await getTemporaryDirectory();
      final savePath = '${tempDir.path}/$safeFileName';
      _downloadedTempFiles.add(savePath);

      final dio = Dio();
      await dio.download(
        downloadUrl,
        savePath,
        cancelToken: cancelToken,
        options: Options(
          headers: bearerHeaders(uri, token),
          followRedirects: token == null,
        ),
        onReceiveProgress: (received, total) {
          if (total > 0) {
            progressNotifier.value = received / total;
          } else {
            progressNotifier.value = null;
          }
        },
      );

      if (!isDialogPopped &&
          dialogContext != null &&
          dialogContext!.mounted) {
        isDialogPopped = true;
        Navigator.of(dialogContext!).pop();
      }

      final openResult = await OpenFilex.open(savePath);
      if (openResult.type != ResultType.done) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                openResult.message.isNotEmpty
                    ? 'Gagal membuka file: ${openResult.message}'
                    : 'Tidak ada aplikasi yang kompatibel untuk membuka file ini',
              ),
              backgroundColor: AppTheme.warning,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } on DioException catch (e) {
      if (!isDialogPopped &&
          dialogContext != null &&
          dialogContext!.mounted) {
        isDialogPopped = true;
        Navigator.of(dialogContext!).pop();
      }
      if (CancelToken.isCancel(e)) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unduhan dibatalkan'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
      if (e.response?.statusCode == 401) {
        await SessionManager.handleHttpUnauthorized(
          path: e.requestOptions.path,
          authorizationHeader: e.requestOptions.headers['Authorization'] ??
              (token != null && token.isNotEmpty ? 'Bearer $token' : null),
          responseData: e.response?.data,
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                SessionManager.extractUnauthorizedMessage(e.response?.data),
              ),
              backgroundColor: AppTheme.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal mengunduh file: ${e.message ?? 'Terjadi kesalahan jaringan'}',
            ),
            backgroundColor: AppTheme.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!isDialogPopped &&
          dialogContext != null &&
          dialogContext!.mounted) {
        isDialogPopped = true;
        Navigator.of(dialogContext!).pop();
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memproses file: $e'),
            backgroundColor: AppTheme.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      progressNotifier.dispose();
    }
  }
}
