import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/quran_models.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/quran_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';

class QuranListScreen extends ConsumerStatefulWidget {
  const QuranListScreen({super.key});

  @override
  ConsumerState<QuranListScreen> createState() => _QuranListScreenState();
}

class _QuranListScreenState extends ConsumerState<QuranListScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openSurah(int nomor, {String? namaLatin, int? initialAyah}) {
    context.push(
      '/ibadah/quran/surah',
      extra: (
        nomor: nomor,
        namaLatin: namaLatin,
        initialAyah: initialAyah,
      ),
    );
  }

  Future<void> _showCacheDialog(QuranState state) async {
    final shouldClear = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Cache Surah Offline',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Saat ini terdapat ${state.cachedSurahCount} surah tersimpan offline (${state.formattedCacheSize}).\n\nMenghapus cache hanya membersihkan teks surah tersimpan dan TIDAK menghapus penanda (bookmark) maupun riwayat terakhir dibaca.',
          style: const TextStyle(fontSize: 13.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00768C),
              foregroundColor: Colors.white,
              minimumSize: const Size(110, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Hapus Cache'),
          ),
        ],
      ),
    );

    if (shouldClear == true && mounted) {
      await ref.read(quranProvider.notifier).clearSurahCache();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cache surah berhasil dibersihkan. Penanda tetap aman.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(quranProvider);
    final notifier = ref.read(quranProvider.notifier);
    final surahCount = state.surahs.isNotEmpty ? state.surahs.length : 114;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        titleSpacing: 0,
        title: const Text(
          'Al-Qur\'an',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Material(
                color: const Color(0xFFEAF8FB),
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  onTap: () => _showCacheDialog(state),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFCBEBF2)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.storage_rounded,
                          size: 13,
                          color: Color(0xFF00768C),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Cache: ${state.formattedCacheSize}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF00768C),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Column(
              children: [
                if (state.lastRead != null) ...[
                  _LastReadHeroCard(
                    lastRead: state.lastRead!,
                    onTap: () => _openSurah(
                      state.lastRead!.surahNomor,
                      namaLatin: state.lastRead!.surahNamaLatin,
                      initialAyah: state.lastRead!.ayahNomor,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _searchController,
                  onChanged: notifier.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'Cari nama surah, arti, atau nomor (mis. Al-Kahfi, 18)',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF94A3B8),
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: Color(0xFF00768C),
                    ),
                    suffixIcon: state.searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              notifier.setSearchQuery('');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFF1F5F9),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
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
                      borderSide: const BorderSide(
                          color: Color(0xFF00768C), width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicator: BoxDecoration(
                      color: const Color(0xFF00768C),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    labelColor: Colors.white,
                    unselectedLabelColor: const Color(0xFF64748B),
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    padding: const EdgeInsets.all(4),
                    tabs: [
                      Tab(text: 'Surah ($surahCount)'),
                      Tab(text: 'Penanda (${state.bookmarks.length})'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _SurahListTab(
                  state: state,
                  onRefresh: notifier.loadInitial,
                  onTapSurah: (s) =>
                      _openSurah(s.nomor, namaLatin: s.namaLatin),
                ),
                _BookmarkListTab(
                  bookmarks: state.bookmarks,
                  onTapBookmark: (b) => _openSurah(
                    b.surahNomor,
                    namaLatin: b.surahNamaLatin,
                    initialAyah: b.ayahNomor,
                  ),
                  onDeleteBookmark: (b) => notifier.toggleBookmark(b),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LastReadHeroCard extends StatelessWidget {
  final QuranLastRead lastRead;
  final VoidCallback onTap;

  const _LastReadHeroCard({
    required this.lastRead,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF005F73), Color(0xFF0096B4)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF005F73).withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.auto_stories_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TERAKHIR DIBACA',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${lastRead.surahNamaLatin} • Ayat ${lastRead.ayahNomor}',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (lastRead.surahNamaArab.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  lastRead.surahNamaArab,
                  style: _safeArabicStyle(
                    fontSize: 18,
                    color: Colors.white,
                  ),
                ),
              ],
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SurahListTab extends StatelessWidget {
  final QuranState state;
  final Future<void> Function() onRefresh;
  final ValueChanged<SurahSummary> onTapSurah;

  const _SurahListTab({
    required this.state,
    required this.onRefresh,
    required this.onTapSurah,
  });

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && state.surahs.isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        itemBuilder: (_, __) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: [
              ShimmerBox(width: 38, height: 38, radius: 10),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerBox(width: 130, height: 15, radius: 4),
                    SizedBox(height: 6),
                    ShimmerBox(width: 170, height: 12, radius: 4),
                  ],
                ),
              ),
              ShimmerBox(width: 56, height: 22, radius: 6),
            ],
          ),
        ),
      );
    }

    if (state.errorMessage != null && state.surahs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 46, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              Text(
                state.errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF475569)),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Coba Lagi'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00768C),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(150, 44),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final surahs = state.filteredSurahs;
    if (surahs.isEmpty) {
      return const Center(
        child: Text(
          'Surah tidak ditemukan.',
          style: TextStyle(color: Color(0xFF64748B)),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: const Color(0xFF00768C),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: surahs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final surah = surahs[index];
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => onTapSurah(surah),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFF1F5F9)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF8FB),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: const Color(0xFFCBEBF2)),
                      ),
                      child: Text(
                        '${surah.nomor}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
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
                            surah.namaLatin,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${surah.arti} • ${surah.tempatTurun} • ${surah.jumlahAyat} Ayat',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      surah.nama,
                      style: _safeArabicStyle(
                        fontSize: 20,
                        color: const Color(0xFF005F73),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BookmarkListTab extends StatelessWidget {
  final List<QuranBookmark> bookmarks;
  final ValueChanged<QuranBookmark> onTapBookmark;
  final ValueChanged<QuranBookmark> onDeleteBookmark;

  const _BookmarkListTab({
    required this.bookmarks,
    required this.onTapBookmark,
    required this.onDeleteBookmark,
  });

  @override
  Widget build(BuildContext context) {
    if (bookmarks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bookmark_border_rounded,
                  size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              const Text(
                'Belum ada ayat yang ditandai',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Ketuk ikon penanda pada ayat saat membaca untuk menyimpannya di sini.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: bookmarks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final bookmark = bookmarks[index];
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: () => onTapBookmark(bookmark),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFF1F5F9)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF8FB),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${bookmark.surahNamaLatin} : Ayat ${bookmark.ayahNomor}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF00768C),
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Hapus Penanda',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onDeleteBookmark(bookmark),
                        icon: const Icon(
                          Icons.bookmark_remove_rounded,
                          color: Color(0xFFEF4444),
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      bookmark.teksArab,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _safeArabicStyle(fontSize: 20),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    bookmark.teksIndonesia,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF475569),
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

TextStyle _safeArabicStyle({
  required double fontSize,
  Color color = const Color(0xFF0F172A),
}) {
  final fallback = TextStyle(
    fontSize: fontSize,
    height: 1.8,
    color: color,
    fontFamily: 'serif',
    fontFamilyFallback: const ['Amiri', 'Noto Naskh Arabic', 'serif'],
  );
  if (!GoogleFonts.config.allowRuntimeFetching) {
    return fallback;
  }
  try {
    return GoogleFonts.amiri(
      textStyle: fallback,
      fontSize: fontSize,
      height: 1.8,
      color: color,
    ).copyWith(
      fontFamilyFallback: const ['serif', 'Noto Naskh Arabic'],
    );
  } catch (_) {
    return fallback;
  }
}
