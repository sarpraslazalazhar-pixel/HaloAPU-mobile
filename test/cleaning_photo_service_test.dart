import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/services/cleaning_photo_service.dart';

void main() {
  group('CleaningPhotoService.computeResizeBounds', () {
    test('scales down landscape image proportionally to maxSide 1024', () {
      final bounds = CleaningPhotoService.computeResizeBounds(4000, 3000);
      expect(bounds.width, 1024);
      expect(bounds.height, 768);
    });

    test('scales down portrait image proportionally to maxSide 1024', () {
      final bounds = CleaningPhotoService.computeResizeBounds(1500, 3000);
      expect(bounds.width, 512);
      expect(bounds.height, 1024);
    });

    test('does not upscale images already smaller than 1024', () {
      final bounds = CleaningPhotoService.computeResizeBounds(800, 600);
      expect(bounds.width, 800);
      expect(bounds.height, 600);
    });
  });

  group('CleaningPhotoService.compressToTargetSize', () {
    test('stops immediately on first step when already <= 100 KB', () async {
      final calls = <({int width, int height, int quality})>[];
      final res = await CleaningPhotoService.compressToTargetSize(
        sourceWidth: 4000,
        sourceHeight: 3000,
        encode: (w, h, q) async {
          calls.add((width: w, height: h, quality: q));
          return 72 * 1024;
        },
      );

      expect(calls.length, 1);
      expect(res.attempts, 1);
      expect(res.sizeBytes, 72 * 1024);
      expect(res.width, 1024);
      expect(res.height, 768);
      expect(res.quality, 68);
    });

    test('steps down quality and dimensions until <= 100 KB', () async {
      final sizes = [
        210 * 1024,
        165 * 1024,
        128 * 1024,
        112 * 1024,
        88 * 1024,
      ];
      int index = 0;

      final res = await CleaningPhotoService.compressToTargetSize(
        sourceWidth: 4000,
        sourceHeight: 3000,
        encode: (w, h, q) async => sizes[index++],
      );

      expect(res.attempts, 5);
      expect(res.sizeBytes, 88 * 1024);
      expect(res.sizeBytes, lessThanOrEqualTo(CleaningPhotoService.targetMaxBytes));
      expect(res.width, 854);
      expect(res.quality, 40);
    });

    test('returns smallest result when all steps exceed 100 KB', () async {
      final sizes = [260, 230, 195, 170, 150, 132, 118, 125].map((k) => k * 1024).toList();
      int index = 0;

      final res = await CleaningPhotoService.compressToTargetSize(
        sourceWidth: 4000,
        sourceHeight: 3000,
        encode: (w, h, q) async => sizes[index++],
      );

      expect(res.attempts, CleaningPhotoService.compressionSteps.length);
      expect(res.sizeBytes, 118 * 1024);
      expect(res.width, 720);
      expect(res.quality, 34);
    });
  });

  group('CleaningPhotoService.extractQrToken', () {
    test('accepts pure UUID and prefixed UUID', () {
      const uuid = '123e4567-e89b-12d3-a456-426614174000';
      expect(CleaningPhotoService.extractQrToken(uuid), uuid);
      expect(
        CleaningPhotoService.extractQrToken('haloapu-cleaning:$uuid'),
        uuid,
      );
      expect(CleaningPhotoService.extractQrToken('12345'), isNull);
    });
  });

  group('CleaningPhotoService helpers', () {
    test('generates valid UUID v4', () {
      final id = CleaningPhotoService.generateUuidV4();
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id),
        isTrue,
      );
    });

    test('formats Jakarta datetime with seconds precision', () {
      final utc = DateTime.utc(2026, 12, 22, 1, 5, 9);
      expect(
        CleaningPhotoService.formatJakartaDateTime(utc),
        '2026-12-22 08:05:09',
      );
    });
  });
}
