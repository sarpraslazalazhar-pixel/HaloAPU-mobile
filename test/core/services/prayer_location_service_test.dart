import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:halo_apu_mobile/core/services/prayer_location_service.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';

class _StubHttpAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;

  _StubHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const sampleCities = [
    PrayerCity(id: '1301', lokasi: 'KOTA JAKARTA'),
    PrayerCity(id: '1302', lokasi: 'KAB. KEPULAUAN SERIBU'),
    PrayerCity(id: '1204', lokasi: 'KAB. BOGOR'),
    PrayerCity(id: '1222', lokasi: 'KOTA BOGOR'),
    PrayerCity(id: '1203', lokasi: 'KAB. BEKASI'),
    PrayerCity(id: '1221', lokasi: 'KOTA BEKASI'),
    PrayerCity(id: '1104', lokasi: 'KAB. TANGERANG'),
    PrayerCity(id: '1107', lokasi: 'KOTA TANGERANG'),
    PrayerCity(id: '1108', lokasi: 'KOTA TANGERANG SELATAN'),
    PrayerCity(id: '1504', lokasi: 'KAB. SLEMAN'),
    PrayerCity(id: '1505', lokasi: 'KOTA YOGYAKARTA'),
    PrayerCity(id: '1434', lokasi: 'KOTA SURAKARTA'),
  ];

  group('PrayerLocationService region matching', () {
    test('maps Jakarta municipalities to KOTA JAKARTA', () {
      final parsed = parseBigDataCloudReverseGeocode({
        'countryCode': 'ID',
        'city': 'Jakarta',
        'locality': 'Kebayoran Baru',
        'principalSubdivision': 'Jawa',
        'localityInfo': {
          'administrative': [
            {'adminLevel': 4, 'name': 'Jakarta'},
            {
              'adminLevel': 5,
              'name': 'Jakarta Selatan',
              'description': 'kota di Provinsi Jakarta',
            },
          ],
        },
      });

      final matched = matchPrayerCityFromHints(sampleCities, parsed.hints);
      expect(matched?.id, '1301');
      expect(parsed.displayArea, 'Kebayoran Baru, Jakarta Selatan');
    });

    test('distinguishes KAB. BOGOR from KOTA BOGOR via adminLevel 5 description', () {
      final kabBogor = parseBigDataCloudReverseGeocode({
        'countryCode': 'ID',
        'city': 'Cibinong',
        'locality': 'Cibinong',
        'localityInfo': {
          'administrative': [
            {
              'adminLevel': 5,
              'name': 'Bogor',
              'description': 'kabupaten di Provinsi Jawa Barat',
            },
          ],
        },
      });

      final kotaBogor = parseBigDataCloudReverseGeocode({
        'countryCode': 'ID',
        'city': 'Bogor',
        'locality': 'Bogor Tengah',
        'localityInfo': {
          'administrative': [
            {
              'adminLevel': 5,
              'name': 'Bogor',
              'description': 'kota di Provinsi Jawa Barat',
            },
          ],
        },
      });

      expect(matchPrayerCityFromHints(sampleCities, kabBogor.hints)?.id, '1204');
      expect(matchPrayerCityFromHints(sampleCities, kotaBogor.hints)?.id, '1222');
    });

    test('prioritizes adminLevel 5 Sleman over city Yogyakarta and matches Tangerang Selatan', () {
      final sleman = parseBigDataCloudReverseGeocode({
        'countryCode': 'ID',
        'city': 'Yogyakarta',
        'locality': 'Sleman',
        'localityInfo': {
          'administrative': [
            {
              'adminLevel': 5,
              'name': 'Sleman',
              'description': 'kabupaten di Daerah Istimewa Yogyakarta',
            },
          ],
        },
      });
      expect(matchPrayerCityFromHints(sampleCities, sleman.hints)?.id, '1504');

      final tangsel = parseBigDataCloudReverseGeocode({
        'countryCode': 'ID',
        'city': 'Tangerang Selatan',
        'locality': 'Ciputat',
        'localityInfo': {
          'administrative': [
            {
              'adminLevel': 5,
              'name': 'Tangerang Selatan',
              'description': 'kota di Provinsi Banten',
            },
          ],
        },
      });
      expect(matchPrayerCityFromHints(sampleCities, tangsel.hints)?.id, '1108');
    });

    test('maps aliases and Nominatim fallback county payloads accurately', () {
      final solo = matchPrayerCityFromHints(
        sampleCities,
        const [LocationRegionHint(name: 'Solo')],
      );
      expect(solo?.id, '1434');

      final nominatim = parseNominatimReverseGeocode({
        'address': {
          'country_code': 'id',
          'county': 'Kabupaten Bekasi',
          'suburb': 'Cikarang Pusat',
          'state': 'Jawa Barat',
        },
      });
      expect(nominatim.countryCode, 'ID');
      expect(matchPrayerCityFromHints(sampleCities, nominatim.hints)?.id, '1203');
    });
  });

  group('PrayerLocationService.detectPrayerCity', () {
    test('returns specific errors when GPS disabled or permission denied', () async {
      final disabledSvc = PrayerLocationService(
        isLocationServiceEnabled: () async => false,
      );
      final disabledRes = await disabledSvc.detectPrayerCity(sampleCities);
      expect(disabledRes.isSuccess, isFalse);
      expect(disabledRes.failure, PrayerLocationFailure.serviceDisabled);

      final deniedSvc = PrayerLocationService(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.denied,
        requestPermission: () async => LocationPermission.denied,
      );
      final deniedRes = await deniedSvc.detectPrayerCity(sampleCities);
      expect(deniedRes.failure, PrayerLocationFailure.permissionDenied);

      final foreverSvc = PrayerLocationService(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.deniedForever,
      );
      final foreverRes = await foreverSvc.detectPrayerCity(sampleCities);
      expect(foreverRes.failure, PrayerLocationFailure.permissionDeniedForever);
    });

    test('rejects coordinates outside Indonesia cleanly', () async {
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter(
        (_) => ResponseBody.fromString(
          jsonEncode({
            'countryCode': 'SG',
            'city': 'Singapore',
            'locality': 'Marina Bay',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );

      final service = PrayerLocationService(
        dio: dio,
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        getCurrentCoordinates: () async =>
            (latitude: 1.2834, longitude: 103.8607),
      );

      final res = await service.detectPrayerCity(sampleCities);
      expect(res.isSuccess, isFalse);
      expect(res.failure, PrayerLocationFailure.outsideIndonesia);
    });

    test('resolves city end-to-end from coordinates using BigDataCloud', () async {
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter(
        (_) => ResponseBody.fromString(
          jsonEncode({
            'countryCode': 'ID',
            'city': 'Tangerang Selatan',
            'locality': 'Ciputat',
            'localityInfo': {
              'administrative': [
                {
                  'adminLevel': 5,
                  'name': 'Tangerang Selatan',
                  'description': 'kota di Provinsi Banten',
                },
              ],
            },
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );

      final service = PrayerLocationService(
        dio: dio,
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        getCurrentCoordinates: () async =>
            (latitude: -6.2886, longitude: 106.7179),
      );

      final res = await service.detectPrayerCity(sampleCities);
      expect(res.isSuccess, isTrue);
      expect(res.city?.id, '1108');
      expect(res.city?.displayName, 'Kota Tangerang Selatan');
      expect(res.detectedArea, 'Ciputat, Tangerang Selatan');
    });
  });
}
