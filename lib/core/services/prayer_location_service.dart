import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';

enum PrayerLocationFailure {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  outsideIndonesia,
  cityNotMatched,
  networkError,
  unknown,
}

class PrayerLocationDetectionResult {
  final PrayerCity? city;
  final String? detectedArea;
  final PrayerLocationFailure? failure;
  final String? message;

  const PrayerLocationDetectionResult._({
    this.city,
    this.detectedArea,
    this.failure,
    this.message,
  });

  const PrayerLocationDetectionResult.success({
    required PrayerCity city,
    String? detectedArea,
  }) : this._(city: city, detectedArea: detectedArea);

  const PrayerLocationDetectionResult.error({
    required PrayerLocationFailure failure,
    required String message,
  }) : this._(failure: failure, message: message);

  bool get isSuccess => city != null && failure == null;
}

class LocationRegionHint {
  final String name;

  /// `'kab'`, `'kota'`, or `null` when unspecified.
  final String? preferredType;

  const LocationRegionHint({
    required this.name,
    this.preferredType,
  });
}

typedef CoordinatesRecord = ({double latitude, double longitude});

class _NormalizedRegion {
  final String coreName;
  final String? type;

  const _NormalizedRegion({
    required this.coreName,
    this.type,
  });
}

const Map<String, ({String core, String? type})> _regionAliases = {
  'JAKARTA PUSAT': (core: 'JAKARTA', type: 'kota'),
  'JAKARTA SELATAN': (core: 'JAKARTA', type: 'kota'),
  'JAKARTA BARAT': (core: 'JAKARTA', type: 'kota'),
  'JAKARTA TIMUR': (core: 'JAKARTA', type: 'kota'),
  'JAKARTA UTARA': (core: 'JAKARTA', type: 'kota'),
  'CENTRAL JAKARTA': (core: 'JAKARTA', type: 'kota'),
  'SOUTH JAKARTA': (core: 'JAKARTA', type: 'kota'),
  'WEST JAKARTA': (core: 'JAKARTA', type: 'kota'),
  'EAST JAKARTA': (core: 'JAKARTA', type: 'kota'),
  'NORTH JAKARTA': (core: 'JAKARTA', type: 'kota'),
  'SPECIAL CAPITAL REGION OF JAKARTA': (core: 'JAKARTA', type: 'kota'),
  'DKI JAKARTA': (core: 'JAKARTA', type: 'kota'),
  'THOUSAND ISLANDS': (core: 'KEPULAUAN SERIBU', type: 'kab'),
  'SOUTH TANGERANG': (core: 'TANGERANG SELATAN', type: 'kota'),
  'WEST BANDUNG': (core: 'BANDUNG BARAT', type: 'kab'),
  'SOLO': (core: 'SURAKARTA', type: 'kota'),
  'JOGJA': (core: 'YOGYAKARTA', type: null),
  'JOGJAKARTA': (core: 'YOGYAKARTA', type: null),
  'SPECIAL REGION OF YOGYAKARTA': (core: 'YOGYAKARTA', type: 'kota'),
  'DI YOGYAKARTA': (core: 'YOGYAKARTA', type: 'kota'),
  'UJUNG PANDANG': (core: 'MAKASSAR', type: 'kota'),
  'SOUTH LAMPUNG': (core: 'LAMPUNG SELATAN', type: 'kab'),
  'NORTH LAMPUNG': (core: 'LAMPUNG UTARA', type: 'kab'),
  'CENTRAL LAMPUNG': (core: 'LAMPUNG TENGAH', type: 'kab'),
  'WEST LAMPUNG': (core: 'LAMPUNG BARAT', type: 'kab'),
  'EAST LAMPUNG': (core: 'LAMPUNG TIMUR', type: 'kab'),
};

String _cleanUpper(String raw) {
  return raw
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

_NormalizedRegion _normalizeRegion(String raw, {String? preferredType}) {
  var cleaned = _cleanUpper(raw);
  var type = preferredType;

  final prefixes = <(String, String?)>[
    ('KABUPATEN ADMINISTRASI ', 'kab'),
    ('KOTA ADMINISTRASI ', 'kota'),
    ('KOTA ADM ', 'kota'),
    ('KABUPATEN ', 'kab'),
    ('KAB ', 'kab'),
    ('REGENCY OF ', 'kab'),
    ('KOTA ', 'kota'),
    ('CITY OF ', 'kota'),
    ('DAERAH KHUSUS IBUKOTA ', null),
    ('DAERAH ISTIMEWA ', null),
    ('PROVINSI ', null),
    ('ADM ', null),
  ];

  var stripped = true;
  while (stripped) {
    stripped = false;
    for (final (prefix, inferredType) in prefixes) {
      if (cleaned.startsWith(prefix)) {
        cleaned = cleaned.substring(prefix.length).trim();
        type ??= inferredType;
        stripped = true;
        break;
      }
    }
  }

  if (cleaned.endsWith(' REGENCY')) {
    cleaned = cleaned.substring(0, cleaned.length - ' REGENCY'.length).trim();
    type ??= 'kab';
  } else if (cleaned.endsWith(' CITY')) {
    cleaned = cleaned.substring(0, cleaned.length - ' CITY'.length).trim();
    type ??= 'kota';
  }

  final alias = _regionAliases[cleaned];
  if (alias != null) {
    return _NormalizedRegion(
      coreName: alias.core,
      type: alias.type ?? type,
    );
  }

  return _NormalizedRegion(coreName: cleaned, type: type);
}

String? _inferTypeFromDescription(String? description) {
  if (description == null || description.trim().isEmpty) return null;
  final lower = description.toLowerCase();
  if (lower.contains('kabupaten') || lower.contains('regency')) {
    return 'kab';
  }
  if (lower.contains('kota') || lower.contains('city')) {
    return 'kota';
  }
  return null;
}

/// Parses BigDataCloud reverse-geocode payload into ordered Indonesian region hints.
({String? countryCode, List<LocationRegionHint> hints, String? displayArea})
    parseBigDataCloudReverseGeocode(Map<String, dynamic> json) {
  final countryCode = json['countryCode']?.toString().trim().toUpperCase();
  final hints = <LocationRegionHint>[];
  final seen = <String>{};

  void addHint(String? name, {String? preferredType}) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return;
    final key = '${trimmed.toLowerCase()}|${preferredType ?? ''}';
    if (seen.add(key)) {
      hints.add(LocationRegionHint(name: trimmed, preferredType: preferredType));
    }
  }

  String? adminLevel5Name;
  final localityInfo = json['localityInfo'];
  if (localityInfo is Map && localityInfo['administrative'] is List) {
    final admins = (localityInfo['administrative'] as List)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    for (final entry in admins) {
      final level = entry['adminLevel'];
      final levelInt = level is int ? level : int.tryParse('$level');
      if (levelInt == 5) {
        final name = entry['name']?.toString().trim();
        final desc = entry['description']?.toString();
        if (name != null && name.isNotEmpty) {
          adminLevel5Name ??= name;
          addHint(name, preferredType: _inferTypeFromDescription(desc));
        }
      }
    }
  }

  final city = json['city']?.toString().trim();
  final locality = json['locality']?.toString().trim();
  final subdivision = json['principalSubdivision']?.toString().trim();

  addHint(city);
  addHint(locality);

  if (localityInfo is Map && localityInfo['administrative'] is List) {
    final admins = (localityInfo['administrative'] as List)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e));
    for (final entry in admins) {
      final level = entry['adminLevel'];
      final levelInt = level is int ? level : int.tryParse('$level');
      if (levelInt == 4) {
        addHint(entry['name']?.toString());
      }
    }
  }
  addHint(subdivision);

  final areaParts = <String>[
    if (locality != null && locality.isNotEmpty) locality,
    if (adminLevel5Name != null &&
        adminLevel5Name.isNotEmpty &&
        adminLevel5Name.toLowerCase() != locality?.toLowerCase())
      adminLevel5Name
    else if (city != null &&
        city.isNotEmpty &&
        city.toLowerCase() != locality?.toLowerCase())
      city,
  ];

  return (
    countryCode: (countryCode != null && countryCode.isNotEmpty)
        ? countryCode
        : null,
    hints: hints,
    displayArea: areaParts.isEmpty ? null : areaParts.join(', '),
  );
}

/// Parses OpenStreetMap Nominatim reverse-geocode payload as a secondary fallback.
({String? countryCode, List<LocationRegionHint> hints, String? displayArea})
    parseNominatimReverseGeocode(Map<String, dynamic> json) {
  final rawAddress = json['address'];
  if (rawAddress is! Map) {
    return (countryCode: null, hints: const [], displayArea: null);
  }

  final address = Map<String, dynamic>.from(rawAddress);
  final countryCode =
      address['country_code']?.toString().trim().toUpperCase();
  final hints = <LocationRegionHint>[];
  final seen = <String>{};

  void addHint(String? name, {String? preferredType}) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return;
    final key = '${trimmed.toLowerCase()}|${preferredType ?? ''}';
    if (seen.add(key)) {
      hints.add(LocationRegionHint(name: trimmed, preferredType: preferredType));
    }
  }

  final city = address['city']?.toString().trim();
  final county = address['county']?.toString().trim();
  final municipality = address['municipality']?.toString().trim();
  final stateDistrict = address['state_district']?.toString().trim();
  final town = address['town']?.toString().trim();
  final suburb = address['suburb']?.toString().trim();
  final state = address['state']?.toString().trim();

  addHint(city);
  addHint(county, preferredType: _inferTypeFromDescription(county));
  addHint(municipality);
  addHint(stateDistrict);
  addHint(town);
  addHint(state);

  final areaParts = <String>[
    if (suburb != null && suburb.isNotEmpty) suburb,
    if (city != null && city.isNotEmpty)
      city
    else if (county != null && county.isNotEmpty)
      county,
  ];

  return (
    countryCode: (countryCode != null && countryCode.isNotEmpty)
        ? countryCode
        : null,
    hints: hints,
    displayArea: areaParts.isEmpty ? null : areaParts.join(', '),
  );
}

/// Matches reverse-geocoded region hints against the official Kemenag city list.
PrayerCity? matchPrayerCityFromHints(
  List<PrayerCity> cities,
  List<LocationRegionHint> hints,
) {
  if (cities.isEmpty || hints.isEmpty) return null;

  final indexed = cities
      .map((city) => (
            city: city,
            norm: _normalizeRegion(city.lokasi),
          ))
      .where((entry) => entry.norm.coreName.isNotEmpty)
      .toList(growable: false);

  for (final hint in hints) {
    final target = _normalizeRegion(
      hint.name,
      preferredType: hint.preferredType,
    );
    if (target.coreName.length < 3) continue;

    // 1. Exact coreName + exact type match (e.g. KAB. BOGOR vs KOTA BOGOR).
    if (target.type != null) {
      for (final entry in indexed) {
        if (entry.norm.coreName == target.coreName &&
            entry.norm.type == target.type) {
          return entry.city;
        }
      }
    }

    // 2. Exact coreName match (prefer KOTA if both KOTA & KAB exist and type is unspecified).
    final exactCoreMatches = indexed
        .where((entry) => entry.norm.coreName == target.coreName)
        .toList(growable: false);
    if (exactCoreMatches.isNotEmpty) {
      if (exactCoreMatches.length == 1) {
        return exactCoreMatches.first.city;
      }
      final kotaMatch = exactCoreMatches
          .where((entry) => entry.norm.type == 'kota')
          .firstOrNull;
      return (kotaMatch ?? exactCoreMatches.first).city;
    }

    // 3. Word-boundary containment (prefer longest matching coreName & matching type).
    final boundaryMatches = indexed.where((entry) {
      final candidateCore = entry.norm.coreName;
      if (candidateCore.length < 4) return false;
      final paddedTarget = ' ${target.coreName} ';
      final paddedCandidate = ' $candidateCore ';
      return paddedTarget.contains(paddedCandidate) ||
          paddedCandidate.contains(paddedTarget);
    }).toList();

    if (boundaryMatches.isNotEmpty) {
      boundaryMatches.sort((a, b) {
        final aTypeMatch =
            target.type != null && a.norm.type == target.type ? 1 : 0;
        final bTypeMatch =
            target.type != null && b.norm.type == target.type ? 1 : 0;
        if (aTypeMatch != bTypeMatch) return bTypeMatch.compareTo(aTypeMatch);

        final lenDiff = b.norm.coreName.length.compareTo(a.norm.coreName.length);
        if (lenDiff != 0) return lenDiff;

        final aKota = a.norm.type == 'kota' ? 1 : 0;
        final bKota = b.norm.type == 'kota' ? 1 : 0;
        return bKota.compareTo(aKota);
      });
      return boundaryMatches.first.city;
    }
  }

  return null;
}

class PrayerLocationService {
  static const String _bigDataCloudUrl =
      'https://api.bigdatacloud.net/data/reverse-geocode-client';
  static const String _nominatimUrl =
      'https://nominatim.openstreetmap.org/reverse';

  final Dio _dio;
  final Future<bool> Function() _isLocationServiceEnabled;
  final Future<LocationPermission> Function() _checkPermission;
  final Future<LocationPermission> Function() _requestPermission;
  final Future<CoordinatesRecord> Function() _getCurrentCoordinates;
  final Future<CoordinatesRecord?> Function() _getLastKnownCoordinates;
  final Future<bool> Function() _openAppSettings;
  final Future<bool> Function() _openLocationSettings;

  PrayerLocationService({
    Dio? dio,
    Future<bool> Function()? isLocationServiceEnabled,
    Future<LocationPermission> Function()? checkPermission,
    Future<LocationPermission> Function()? requestPermission,
    Future<CoordinatesRecord> Function()? getCurrentCoordinates,
    Future<CoordinatesRecord?> Function()? getLastKnownCoordinates,
    Future<bool> Function()? openAppSettings,
    Future<bool> Function()? openLocationSettings,
  })  : _dio = dio ?? _createDefaultDio(),
        _isLocationServiceEnabled =
            isLocationServiceEnabled ?? Geolocator.isLocationServiceEnabled,
        _checkPermission = checkPermission ?? Geolocator.checkPermission,
        _requestPermission = requestPermission ?? Geolocator.requestPermission,
        _getCurrentCoordinates =
            getCurrentCoordinates ?? _defaultCurrentCoordinates,
        _getLastKnownCoordinates =
            getLastKnownCoordinates ?? _defaultLastKnownCoordinates,
        _openAppSettings = openAppSettings ?? Geolocator.openAppSettings,
        _openLocationSettings =
            openLocationSettings ?? Geolocator.openLocationSettings;

  static Dio _createDefaultDio() {
    return Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
  }

  static Future<CoordinatesRecord> _defaultCurrentCoordinates() async {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return (latitude: position.latitude, longitude: position.longitude);
  }

  static Future<CoordinatesRecord?> _defaultLastKnownCoordinates() async {
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position == null) return null;
      return (latitude: position.latitude, longitude: position.longitude);
    } catch (_) {
      return null;
    }
  }

  Future<bool> openAppSettings() => _openAppSettings();

  Future<bool> openLocationSettings() => _openLocationSettings();

  Future<PrayerLocationDetectionResult> detectPrayerCity(
    List<PrayerCity> availableCities,
  ) async {
    try {
      final serviceEnabled = await _isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.serviceDisabled,
          message:
              'Layanan GPS sedang nonaktif. Aktifkan GPS perangkat untuk mendeteksi kota otomatis.',
        );
      }

      var permission = await _checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.permissionDenied,
          message:
              'Izin lokasi ditolak. Izinkan akses lokasi agar jadwal shalat menyesuaikan kota Anda.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.permissionDeniedForever,
          message:
              'Izin lokasi diblokir permanen. Buka Pengaturan aplikasi untuk mengaktifkan akses lokasi.',
        );
      }

      CoordinatesRecord? coords;
      try {
        coords = await _getCurrentCoordinates();
      } on TimeoutException {
        coords = await _getLastKnownCoordinates();
      } catch (_) {
        coords = await _getLastKnownCoordinates();
      }

      if (coords == null) {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.timeout,
          message:
              'Koordinat GPS belum ditemukan. Pastikan sinyal GPS/jaringan aktif lalu coba lagi.',
        );
      }

      final geocode = await _reverseGeocode(coords.latitude, coords.longitude);
      if (geocode == null) {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.networkError,
          message:
              'Gagal mengenali nama kota dari GPS. Periksa koneksi internet Anda lalu coba lagi.',
        );
      }

      if (geocode.countryCode != null && geocode.countryCode != 'ID') {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.outsideIndonesia,
          message:
              'Lokasi GPS berada di luar Indonesia. Jadwal Kemenag RI hanya mencakup wilayah Indonesia; silakan pilih kota manual.',
        );
      }

      final matched = matchPrayerCityFromHints(availableCities, geocode.hints);
      if (matched == null) {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.cityNotMatched,
          message:
              'Kota dari lokasi GPS belum cocok dengan daftar Kemenag RI. Silakan pilih kota secara manual.',
        );
      }

      return PrayerLocationDetectionResult.success(
        city: matched,
        detectedArea: geocode.displayArea,
      );
    } catch (_) {
      return const PrayerLocationDetectionResult.error(
        failure: PrayerLocationFailure.unknown,
        message: 'Terjadi kendala saat mendeteksi lokasi GPS. Coba lagi.',
      );
    }
  }

  Future<({String? countryCode, List<LocationRegionHint> hints, String? displayArea})?>
      _reverseGeocode(double latitude, double longitude) async {
    try {
      final response = await _dio.get<dynamic>(
        _bigDataCloudUrl,
        queryParameters: {
          'latitude': latitude,
          'longitude': longitude,
          'localityLanguage': 'id',
        },
      );
      final data = response.data;
      if (data is Map) {
        final parsed = parseBigDataCloudReverseGeocode(
          Map<String, dynamic>.from(data),
        );
        if (parsed.hints.isNotEmpty || parsed.countryCode != null) {
          return parsed;
        }
      }
    } catch (_) {
      // Fallback ke Nominatim bila BigDataCloud tidak terjangkau.
    }

    try {
      final response = await _dio.get<dynamic>(
        _nominatimUrl,
        queryParameters: {
          'format': 'jsonv2',
          'lat': latitude,
          'lon': longitude,
          'zoom': 10,
          'accept-language': 'id',
        },
        options: Options(
          headers: const {'User-Agent': 'HaloAPU-Mobile/1.1'},
        ),
      );
      final data = response.data;
      if (data is Map) {
        final parsed = parseNominatimReverseGeocode(
          Map<String, dynamic>.from(data),
        );
        if (parsed.hints.isNotEmpty || parsed.countryCode != null) {
          return parsed;
        }
      }
    } catch (_) {
      return null;
    }

    return null;
  }
}

final prayerLocationServiceProvider = Provider<PrayerLocationService>(
  (ref) => PrayerLocationService(),
);
