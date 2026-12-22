import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/services/cleaning_photo_service.dart';

void main() {
  group('CleaningPhotoService.computeResizeBounds', () {
    test('scales down landscape image proportionally to maxSide 1280', () {
      final bounds = CleaningPhotoService.computeResizeBounds(4000, 3000);
      expect(bounds.width, 1280);
      expect(bounds.height, 960);
    });

    test('scales down portrait image proportionally to maxSide 1280', () {
      final bounds = CleaningPhotoService.computeResizeBounds(1500, 3000);
      expect(bounds.width, 640);
      expect(bounds.height, 1280);
    });

    test('does not upscale images already smaller than 1280', () {
      final bounds = CleaningPhotoService.computeResizeBounds(800, 600);
      expect(bounds.width, 800);
      expect(bounds.height, 600);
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
