import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/services/prayer_location_service.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/prayer_provider.dart';

class CityPickerSheet extends ConsumerStatefulWidget {
  final PrayerCity selectedCity;

  const CityPickerSheet({
    super.key,
    required this.selectedCity,
  });

  static Future<PrayerCity?> show(
    BuildContext context, {
    required PrayerCity selectedCity,
  }) {
    return showModalBottomSheet<PrayerCity>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CityPickerSheet(selectedCity: selectedCity),
    );
  }

  @override
  ConsumerState<CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends ConsumerState<CityPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<PrayerCity> _cities = const [];
  bool _isLoading = true;
  String? _error;
  bool _isDetectingGps = false;
  String? _gpsError;
  PrayerLocationFailure? _gpsFailure;

  @override
  void initState() {
    super.initState();
    _loadCities('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCities(String query) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result =
          await ref.read(prayerProvider.notifier).searchCities(query);
      if (!mounted) return;
      setState(() {
        _cities = result;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Gagal memuat daftar kota.';
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () {
      _loadCities(value);
    });
  }

  Future<void> _detectGpsLocation() async {
    if (_isDetectingGps) return;
    setState(() {
      _isDetectingGps = true;
      _gpsError = null;
      _gpsFailure = null;
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    final notifier = ref.read(prayerProvider.notifier);
    final result = await notifier.detectAndSelectCityByGps();
    if (!mounted) return;

    if (result.isSuccess && result.city != null) {
      final cityName = result.city!.displayName;
      Navigator.of(context).pop();
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Lokasi jadwal shalat diperbarui ke $cityName (GPS)'),
          backgroundColor: const Color(0xFF00768C),
        ),
      );
      return;
    }

    setState(() {
      _isDetectingGps = false;
      _gpsError = result.message ?? 'Gagal mendeteksi lokasi GPS.';
      _gpsFailure = result.failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: maxHeight,
        child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFF00768C),
                  size: 22,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Pilih Kota / Kabupaten',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari kota atau kabupaten (mis. Bandung, Surabaya)',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF94A3B8),
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: Color(0xFF00768C),
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          _loadCities('');
                          setState(() {});
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFFF1F5F9),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide:
                      const BorderSide(color: Color(0xFF00768C), width: 1.5),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: const Color(0xFFEAF8FB),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: _isDetectingGps ? null : _detectGpsLocation,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFCBEBF2)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: _isDetectingGps
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF00768C),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.my_location_rounded,
                                      size: 18,
                                      color: Color(0xFF00768C),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isDetectingGps
                                      ? 'Mendeteksi lokasi GPS...'
                                      : 'Gunakan Lokasi Saat Ini (GPS)',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF005F73),
                                  ),
                                ),
                                const SizedBox(height: 1),
                                const Text(
                                  'Sesuaikan kota jadwal shalat otomatis via GPS',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!_isDetectingGps)
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Color(0xFF00768C),
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_gpsError != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.location_off_rounded,
                          size: 18,
                          color: Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _gpsError!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF991B1B),
                              height: 1.35,
                            ),
                          ),
                        ),
                        if (_gpsFailure ==
                                PrayerLocationFailure.permissionDeniedForever ||
                            _gpsFailure ==
                                PrayerLocationFailure.serviceDisabled)
                          TextButton(
                            onPressed: () {
                              final notifier =
                                  ref.read(prayerProvider.notifier);
                              if (_gpsFailure ==
                                  PrayerLocationFailure
                                      .permissionDeniedForever) {
                                notifier.openAppSettings();
                              } else {
                                notifier.openLocationSettings();
                              }
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFB91C1C),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              _gpsFailure ==
                                      PrayerLocationFailure.serviceDisabled
                                  ? 'Aktifkan'
                                  : 'Pengaturan',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF00768C)),
                  )
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _error!,
                              style: const TextStyle(color: Color(0xFF64748B)),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () =>
                                  _loadCities(_searchController.text),
                              child: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                      )
                    : _cities.isEmpty
                        ? const Center(
                            child: Text(
                              'Kota tidak ditemukan.',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: _cities.length,
                            separatorBuilder: (_, __) => const Divider(
                              height: 1,
                              indent: 20,
                              endIndent: 20,
                              color: Color(0xFFF1F5F9),
                            ),
                            itemBuilder: (context, index) {
                              final city = _cities[index];
                              final isSelected =
                                  city.id == widget.selectedCity.id;
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 2),
                                leading: Icon(
                                  isSelected
                                      ? Icons.radio_button_checked_rounded
                                      : Icons.location_city_rounded,
                                  color: isSelected
                                      ? const Color(0xFF00768C)
                                      : const Color(0xFF94A3B8),
                                  size: 20,
                                ),
                                title: Text(
                                  city.displayName,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? const Color(0xFF00768C)
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                trailing: isSelected
                                    ? const Icon(
                                        Icons.check_circle_rounded,
                                        color: Color(0xFF00768C),
                                        size: 20,
                                      )
                                    : null,
                                onTap: () => Navigator.of(context).pop(city),
                              );
                            },
                          ),
          ),
        ],
      ),
      ),
    );
  }
}
