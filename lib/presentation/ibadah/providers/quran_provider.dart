import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/data/repositories/quran_repository.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/quran_models.dart';

class QuranState {
  final List<SurahSummary> surahs;
  final String searchQuery;
  final QuranLastRead? lastRead;
  final List<QuranBookmark> bookmarks;
  final int cachedSurahCount;
  final int approximateCacheBytes;
  final bool isLoading;
  final String? errorMessage;
  final double arabicFontSize;
  final bool showLatin;
  final bool showTranslation;
  final bool showTajwid;

  const QuranState({
    this.surahs = const [],
    this.searchQuery = '',
    this.lastRead,
    this.bookmarks = const [],
    this.cachedSurahCount = 0,
    this.approximateCacheBytes = 0,
    this.isLoading = true,
    this.errorMessage,
    this.arabicFontSize = 26.0,
    this.showLatin = true,
    this.showTranslation = true,
    this.showTajwid = true,
  });

  List<SurahSummary> get filteredSurahs {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return surahs;
    return surahs.where((s) {
      return s.namaLatin.toLowerCase().contains(q) ||
          s.arti.toLowerCase().contains(q) ||
          s.tempatTurun.toLowerCase().contains(q) ||
          s.nomor.toString() == q;
    }).toList(growable: false);
  }

  Set<String> get bookmarkKeys =>
      bookmarks.map((b) => b.key).toSet();

  String get formattedCacheSize {
    final mb = approximateCacheBytes / (1024 * 1024);
    if (mb < 0.05 && approximateCacheBytes > 0) {
      return '0.1 MB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  QuranState copyWith({
    List<SurahSummary>? surahs,
    String? searchQuery,
    QuranLastRead? lastRead,
    bool clearLastRead = false,
    List<QuranBookmark>? bookmarks,
    int? cachedSurahCount,
    int? approximateCacheBytes,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    double? arabicFontSize,
    bool? showLatin,
    bool? showTranslation,
    bool? showTajwid,
  }) {
    return QuranState(
      surahs: surahs ?? this.surahs,
      searchQuery: searchQuery ?? this.searchQuery,
      lastRead: clearLastRead ? null : (lastRead ?? this.lastRead),
      bookmarks: bookmarks ?? this.bookmarks,
      cachedSurahCount: cachedSurahCount ?? this.cachedSurahCount,
      approximateCacheBytes:
          approximateCacheBytes ?? this.approximateCacheBytes,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      arabicFontSize: arabicFontSize ?? this.arabicFontSize,
      showLatin: showLatin ?? this.showLatin,
      showTranslation: showTranslation ?? this.showTranslation,
      showTajwid: showTajwid ?? this.showTajwid,
    );
  }
}

class QuranNotifier extends StateNotifier<QuranState> {
  final QuranRepository _repository;

  QuranNotifier(
    this._repository, {
    bool autoLoad = true,
  }) : super(const QuranState()) {
    if (autoLoad) {
      Future.microtask(() => loadInitial());
    }
  }

  Future<void> loadInitial() async {
    if (!mounted) return;
    state = state.copyWith(
      isLoading: state.surahs.isEmpty,
      clearError: true,
    );

    try {
      final results = await Future.wait([
        _repository.getSurahList(),
        _repository.getLastRead(),
        _repository.getBookmarks(),
        _repository.getCachedSurahCount(),
        _repository.getApproximateCacheBytes(),
        _repository.getDisplaySettings(),
      ]);
      if (!mounted) return;

      final surahs = results[0] as List<SurahSummary>;
      final lastRead = results[1] as QuranLastRead?;
      final bookmarks = results[2] as List<QuranBookmark>;
      final cachedCount = results[3] as int;
      final cacheBytes = results[4] as int;
      final displaySettings = results[5] as ({
        double arabicFontSize,
        bool showLatin,
        bool showTranslation,
        bool showTajwid,
      });

      state = state.copyWith(
        surahs: surahs,
        lastRead: lastRead,
        clearLastRead: lastRead == null,
        bookmarks: bookmarks,
        cachedSurahCount: cachedCount,
        approximateCacheBytes: cacheBytes,
        arabicFontSize: displaySettings.arabicFontSize,
        showLatin: displaySettings.showLatin,
        showTranslation: displaySettings.showTranslation,
        showTajwid: displaySettings.showTajwid,
        isLoading: false,
        errorMessage: surahs.isEmpty
            ? 'Daftar surah tidak dapat dimuat. Periksa koneksi internet Anda.'
            : null,
        clearError: surahs.isNotEmpty,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat Al-Qur\'an: $e',
      );
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Future<void> refreshCacheStats() async {
    try {
      final results = await Future.wait([
        _repository.getCachedSurahCount(),
        _repository.getApproximateCacheBytes(),
      ]);
      if (!mounted) return;
      state = state.copyWith(
        cachedSurahCount: results[0],
        approximateCacheBytes: results[1],
      );
    } catch (_) {
      // Abaikan jika gagal menghitung statistik cache
    }
  }

  Future<void> clearSurahCache() async {
    await _repository.clearSurahCache();
    await refreshCacheStats();
  }

  Future<void> saveLastRead(QuranLastRead lastRead) async {
    if (!mounted) return;
    state = state.copyWith(lastRead: lastRead);
    await _repository.saveLastRead(lastRead);
  }

  Future<bool> toggleBookmark(QuranBookmark bookmark) async {
    final wasBookmarked =
        state.bookmarks.any((b) => b.key == bookmark.key);
    final updated = await _repository.toggleBookmark(bookmark);
    if (!mounted) return !wasBookmarked;
    state = state.copyWith(bookmarks: updated);
    return !wasBookmarked;
  }

  void _persistDisplaySettings() {
    _repository.saveDisplaySettings(
      arabicFontSize: state.arabicFontSize,
      showLatin: state.showLatin,
      showTranslation: state.showTranslation,
      showTajwid: state.showTajwid,
    );
  }

  void setArabicFontSize(double size) {
    state = state.copyWith(arabicFontSize: size.clamp(22.0, 34.0));
    _persistDisplaySettings();
  }

  void toggleLatin(bool value) {
    state = state.copyWith(showLatin: value);
    _persistDisplaySettings();
  }

  void toggleTranslation(bool value) {
    state = state.copyWith(showTranslation: value);
    _persistDisplaySettings();
  }

  void toggleTajwid(bool value) {
    state = state.copyWith(showTajwid: value);
    _persistDisplaySettings();
  }
}

final quranProvider = StateNotifierProvider<QuranNotifier, QuranState>((ref) {
  return QuranNotifier(ref.watch(quranRepositoryProvider));
});

final surahDetailProvider =
    FutureProvider.autoDispose.family<SurahDetail, int>((ref, nomor) async {
  final detail = await ref.watch(quranRepositoryProvider).getSurahDetail(nomor);
  ref.read(quranProvider.notifier).refreshCacheStats();
  return detail;
});
