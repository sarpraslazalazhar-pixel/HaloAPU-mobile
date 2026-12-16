import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:halo_apu_mobile/core/config/api_config.dart';
import 'package:halo_apu_mobile/core/services/attachment_service.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AttachmentService.resolveAttachmentUrl', () {
    test('handles null and empty input', () {
      expect(AttachmentService.resolveAttachmentUrl(null), '');
      expect(AttachmentService.resolveAttachmentUrl(''), '');
      expect(AttachmentService.resolveAttachmentUrl({}), '');
    });

    test('resolves relative path without storage prefix', () {
      final res = AttachmentService.resolveAttachmentUrl('ticket-attachments/sample.pdf');
      expect(res, '${ApiConfig.baseUrl}/attachments/serve?path=ticket-attachments/sample.pdf');
    });

    test('cleans leading storage/ and slashes', () {
      final res = AttachmentService.resolveAttachmentUrl('/storage/ticket-attachments/sample.pdf');
      expect(res, '${ApiConfig.baseUrl}/attachments/serve?path=ticket-attachments/sample.pdf');
    });

    test('cleans public/ prefix', () {
      final res = AttachmentService.resolveAttachmentUrl('public/ticket-attachments/image.png');
      expect(res, '${ApiConfig.baseUrl}/attachments/serve?path=ticket-attachments/image.png');
    });

    test('handles Map with path, file_path, or url', () {
      expect(
        AttachmentService.resolveAttachmentUrl({'path': 'storage/doc.pdf'}),
        '${ApiConfig.baseUrl}/attachments/serve?path=doc.pdf',
      );
      expect(
        AttachmentService.resolveAttachmentUrl({'file_path': '/storage/doc.pdf'}),
        '${ApiConfig.baseUrl}/attachments/serve?path=doc.pdf',
      );
      expect(
        AttachmentService.resolveAttachmentUrl({'url': 'https://dev.haloapu.id/storage/doc.pdf'}),
        '${ApiConfig.baseUrl}/attachments/serve?path=doc.pdf',
      );
    });

    test('handles full url with /attachments/serve?path=', () {
      final url = '${ApiConfig.baseUrl}/attachments/serve?path=storage/doc.pdf';
      expect(
        AttachmentService.resolveAttachmentUrl(url),
        '${ApiConfig.baseUrl}/attachments/serve?path=doc.pdf',
      );
    });

    test('preserves external url that has no /storage/ or /attachments/serve', () {
      const extUrl = 'https://example.com/files/manual.pdf';
      expect(AttachmentService.resolveAttachmentUrl(extUrl), extUrl);
    });

    test('resolves avatars relative and absolute paths to serve endpoint', () {
      expect(
        AttachmentService.resolveAttachmentUrl('avatars/user_1.jpg'),
        '${ApiConfig.baseUrl}/attachments/serve?path=avatars/user_1.jpg',
      );
      expect(
        AttachmentService.resolveAttachmentUrl('/storage/avatars/user_1.jpg'),
        '${ApiConfig.baseUrl}/attachments/serve?path=avatars/user_1.jpg',
      );
      expect(
        AttachmentService.resolveAttachmentUrl('https://dev.haloapu.id/api/attachments/serve?path=avatars/user_1.jpg'),
        '${ApiConfig.baseUrl}/attachments/serve?path=avatars/user_1.jpg',
      );
      expect(
        AttachmentService.resolveAttachmentUrl('https://dev.haloapu.id/storage/avatars/user_1.jpg'),
        '${ApiConfig.baseUrl}/attachments/serve?path=avatars/user_1.jpg',
      );
    });
  });

  group('AttachmentService.isImage', () {
    test('detects image by extension', () {
      expect(AttachmentService.isImage('photo.jpg'), true);
      expect(AttachmentService.isImage('photo.JPEG'), true);
      expect(AttachmentService.isImage('photo.png'), true);
      expect(AttachmentService.isImage('photo.gif'), true);
      expect(AttachmentService.isImage('photo.webp'), true);
      expect(AttachmentService.isImage('photo.bmp'), true);
      expect(AttachmentService.isImage('photo.heic'), true);
      expect(AttachmentService.isImage('document.pdf'), false);
      expect(AttachmentService.isImage('data.docx'), false);
    });

    test('detects image by mimeType', () {
      expect(AttachmentService.isImage('file_without_ext', 'image/jpeg'), true);
      expect(AttachmentService.isImage('file_without_ext', 'image/png'), true);
      expect(AttachmentService.isImage('document.pdf', 'application/pdf'), false);
    });
  });

  test('mengirim bearer hanya ke origin HTTPS API', () {
    final base = Uri.parse(ApiConfig.baseUrl);
    const token = 'fixture-token';
    expect(AttachmentService.bearerHeaders(base, token), {'Authorization': 'Bearer $token'});
    for (final uri in [
      base.replace(scheme: 'http'),
      base.replace(host: 'cdn.${base.host}'),
      base.replace(port: 8443),
      base.replace(host: 'outside.example'),
    ]) {
      expect(AttachmentService.bearerHeaders(uri, token), isNull);
    }
  });

  test('menolak redirect untuk gambar yang memakai bearer', () async {
    AttachmentService.setCachedToken('fixture-token');
    addTearDown(AttachmentService.clearTokenCache);
    final uri = Uri.parse('${ApiConfig.baseUrl}/attachments/serve?path=fixture');
    final client = MockClient((request) async {
      expect(request.url, uri);
      expect(request.followRedirects, isFalse);
      expect(request.headers['authorization'], 'Bearer fixture-token');
      return http.Response('', 302, headers: {'location': 'https://outside.example'});
    });

    await http.runWithClient(
      () => expectLater(AttachmentService.fetchPrivateImage(uri), throwsStateError),
      () => client,
    );
  });

  group('AttachmentService token cache', () {
    test('manages cached token synchronously and allows clear', () {
      AttachmentService.clearTokenCache();
      expect(AttachmentService.cachedToken, isNull);
      AttachmentService.setCachedToken('test_token_123');
      expect(AttachmentService.cachedToken, 'test_token_123');
      AttachmentService.clearTokenCache();
      expect(AttachmentService.cachedToken, isNull);
    });

    test('deletes tracked temporary downloaded files on clearDownloadedTempFiles / clearTokenCache', () async {
      final tempDir = await Directory.systemTemp.createTemp('halo_apu_attach_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final tempFile = File('${tempDir.path}/sensitive_invoice.pdf');
      await tempFile.writeAsString('secret content');
      expect(await tempFile.exists(), isTrue);

      AttachmentService.trackTempFileForTesting(tempFile.path);
      expect(AttachmentService.trackedTempFilesForTesting, contains(tempFile.path));

      AttachmentService.clearTokenCache();
      await AttachmentService.clearDownloadedTempFiles();

      expect(await tempFile.exists(), isFalse);
      expect(AttachmentService.trackedTempFilesForTesting, isEmpty);
    });
  });

  group('AttachmentService document & office support', () {
    test('isAllowedExtension accepts documents, office files, archives, and images', () {
      for (final name in [
        'surat.pdf',
        'Laporan.DOC',
        'laporan.docx',
        'rekap.xls',
        'rekap.XLSX',
        'materi.ppt',
        'materi.pptx',
        'data.csv',
        'memo.rtf',
        'dokumen.odt',
        'tabel.ods',
        'slide.odp',
        'arsip.zip',
        'foto.jpg',
        'foto.jpeg',
        'foto.png',
        'foto.webp',
      ]) {
        expect(AttachmentService.isAllowedExtension(name), isTrue, reason: name);
      }

      for (final blocked in ['catatan.txt', 'program.exe', 'script.php', 'index.html', 'app.apk', 'video.mp4', 'noext']) {
        expect(AttachmentService.isAllowedExtension(blocked), isFalse, reason: blocked);
      }

      expect(AttachmentService.isAllowedExtension('foto.webp', imagesOnly: true), isTrue);
      expect(AttachmentService.isAllowedExtension('surat.pdf', imagesOnly: true), isFalse);
    });

    test('resolveUploadMimeType returns official MIME for Office OOXML even with ZIP bytes', () {
      final zipHeader = [0x50, 0x4B, 0x03, 0x04, 0x14, 0x00];
      expect(
        AttachmentService.resolveUploadMimeType('dokumen.docx', zipHeader),
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
      expect(
        AttachmentService.resolveUploadMimeType('rekap.xlsx', zipHeader),
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      expect(
        AttachmentService.resolveUploadMimeType('presentasi.pptx', zipHeader),
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      );
      expect(
        AttachmentService.resolveUploadMimeType('arsip.zip', zipHeader),
        'application/zip',
      );
      expect(
        AttachmentService.resolveUploadMimeType('surat.pdf', [0x25, 0x50, 0x44, 0x46]),
        'application/pdf',
      );
      expect(
        AttachmentService.resolveUploadMimeType('attachment', [0x25, 0x50, 0x44, 0x46]),
        'application/pdf',
      );
    });

    test('normalizeUploadFileName preserves document names and maps missing extensions properly', () {
      expect(
        AttachmentService.normalizeUploadFileName('presentasi_q4.pptx', 'application/vnd.openxmlformats-officedocument.presentationml.presentation'),
        'presentasi_q4.pptx',
      );
      expect(
        AttachmentService.normalizeUploadFileName('dokumen_tanpa_ext', 'application/pdf'),
        'dokumen_tanpa_ext.pdf',
      );
      expect(
        AttachmentService.normalizeUploadFileName(
          'attachment',
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ),
        matches(RegExp(r'^lampiran_\d+\.docx$')),
      );
    });

    test('createMultipartFile sets accurate filename and contentType for pdf/docx/xlsx/pptx', () async {
      final cases = <String, String>{
        'panduan.pdf': 'application/pdf',
        'proposal.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'anggaran.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'deck.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      };

      for (final entry in cases.entries) {
        final xfile = XFile.fromData(
          Uint8List.fromList([0x50, 0x4B, 0x03, 0x04]),
          path: entry.key,
          name: entry.key,
        );
        final multipart = await AttachmentService.createMultipartFile(xfile);
        expect(multipart.filename, entry.key);
        expect(multipart.contentType.toString(), entry.value);
      }
    });

    test('fileVisual assigns distinct badges for pdf, word, excel, ppt, csv, txt, zip, image', () {
      expect(AttachmentService.fileVisual('a.pdf').badge, 'PDF');
      expect(AttachmentService.fileVisual('a.docx').badge, 'DOC');
      expect(AttachmentService.fileVisual('a.xlsx').badge, 'XLS');
      expect(AttachmentService.fileVisual('a.pptx').badge, 'PPT');
      expect(AttachmentService.fileVisual('a.csv').badge, 'CSV');
      expect(AttachmentService.fileVisual('a.txt').badge, 'TXT');
      expect(AttachmentService.fileVisual('a.zip').badge, 'ZIP');
      expect(AttachmentService.fileVisual('a.webp').badge, 'IMG');
    });
  });
}
