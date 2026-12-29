import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/services/attachment_service.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_monitor_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_schedule_model.dart';
import 'package:halo_apu_mobile/domain/models/user_profile_model.dart';

void main() {
  group('UserProfile backward compatibility & roles', () {
    test('parses legacy JSON without roles/permissions', () {
      final profile = UserProfile.fromJson({
        'username': 'budi',
        'name': 'Budi',
        'email': 'budi@example.com',
        'phone': '08123',
        'department': 'IT',
        'division': 'Ops',
        'position': 'Staff',
        'avatarUrl': '',
      });

      expect(profile.role, '');
      expect(profile.roles, isEmpty);
      expect(profile.permissions, isEmpty);
      expect(profile.isOb, isFalse);
      expect(profile.isObReport, isFalse);
    });

    test('detects ob, ob_report, and superadmin roles accurately', () {
      final ob = UserProfile.fromJson({
        'username': 'ob1',
        'name': 'OB 1',
        'email': 'ob1@example.com',
        'phone': '',
        'department': '',
        'division': '',
        'position': '',
        'avatarUrl': '',
        'role': 'admin',
        'roles': ['ob'],
      });
      expect(ob.isOb, isTrue);
      expect(ob.isObReport, isFalse);

      final report = ob.copyWith(roles: ['ob_report']);
      expect(report.isOb, isFalse);
      expect(report.isObReport, isTrue);

      final superAdmin = ob.copyWith(roles: ['Super Admin']);
      expect(superAdmin.isSuperAdminRole, isTrue);
      expect(superAdmin.isObReport, isTrue);

      final gaWithPermission = UserProfile.fromJson({
        'username': 'ga1',
        'name': 'GA 1',
        'email': 'ga1@example.com',
        'phone': '',
        'department': 'GA',
        'division': 'Ops',
        'position': 'Staff',
        'avatarUrl': '',
        'role': 'admin',
        'roles': ['operator'],
        'permissions': ['akses-checklist-kebersihan'],
      });
      expect(gaWithPermission.canChecklistCleaning, isTrue);
      expect(gaWithPermission.isOb, isTrue);
      expect(gaWithPermission.isObReport, isFalse);

      final gaWithoutPermission = gaWithPermission.copyWith(permissions: []);
      expect(gaWithoutPermission.canChecklistCleaning, isFalse);
    });
  });

  group('Cleaning models JSON parsing', () {
    test('parses scan checklist result', () {
      final result = CleaningScanResult.fromJson({
        'mode': 'checklist',
        'can_submit': true,
        'area': {
          'id': 1,
          'parent_id': 10,
          'parent_name': 'Gedung A',
          'name': 'Pantry',
          'full_name': 'Gedung A › Pantry',
          'code': 'GDG-A-PNT',
          'floor_or_building': 'Lantai 2',
          'is_active': true,
        },
        'selected_schedule': {
          'id': 5,
          'title': 'Pembersihan Pagi',
          'frequency': 'daily',
          'start_time': '06:00:00',
          'deadline_time': '09:00:00',
          'max_photos': 2,
          'status': 'in_progress',
          'tasks': [
            {'id': 101, 'name': 'Menyapu', 'is_required': true},
            {'id': 102, 'name': 'Mengepel', 'is_required': true},
          ],
        },
      });

      expect(result.isChecklistMode, isTrue);
      expect(result.area.fullName, 'Gedung A › Pantry');
      expect(result.selectedSchedule?.tasks.length, 2);
      expect(result.selectedSchedule?.maxPhotos, 2);
    });

    test('parses my-today and monitor payloads', () {
      final today = CleaningTodayResponse.fromJson({
        'date': '2026-12-22',
        'summary': {
          'total': 3,
          'pending': 1,
          'in_progress': 0,
          'completed_on_time': 1,
          'completed_late': 1,
          'missed': 0,
        },
        'items': [],
      });
      expect(today.summary.completedTotal, 2);

      final monitor = CleaningMonitorResponse.fromJson({
        'summary': {'total': 1, 'completed_on_time': 1},
        'filters': {'date_from': '2026-12-22', 'date_to': '2026-12-22'},
        'items': [
          {
            'id': 9,
            'status': 'completed_on_time',
            'duration_seconds': 125,
            'ob': {'id': 2, 'name': 'Sari'},
            'photos_count': 1,
            'attachments': [
              {
                'id': 77,
                'mime_type': 'image/webp',
                'url': 'https://haloapu.test/api/admin/cleaning/attachments/77',
              }
            ],
          }
        ],
      });
      expect(monitor.items.first.formattedDuration, '02:05');
      expect(monitor.items.first.obName, 'Sari');
    });

    test('resolveAttachmentUrl keeps cleaning attachment endpoint intact', () {
      const url = 'https://haloapu.test/api/admin/cleaning/attachments/42';
      expect(AttachmentService.resolveAttachmentUrl(url), url);
    });
  });
}
