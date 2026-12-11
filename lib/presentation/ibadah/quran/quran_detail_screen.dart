import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/quran_models.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/quran_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';

class QuranDetailScreen extends ConsumerStatefulWidget {
  final int nomor;
  final String? namaLatin;
  final int? initialAyah;

  const QuranDetailScreen({
    super.key,
    required this.nomor,
    this.namaLatin,
    this.initialAyah,
  });

  @override
  ConsumerState<QuranDetailScreen> createState() => _QuranDetailScreenState();
}

class _QuranDetailScreenState extends ConsumerState<QuranDetailScreen> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _targetAyahKey = GlobalKey();
  bool _didJumpToInitialAyah = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeJumpToInitialAyah(SurahDetail detail) {
    if (_didJumpToInitialAyah) return;
    final target = widget.initialAyah;
    if (target == null || target <= 1 || target > detail.ayat.length) {
      _didJumpToInitialAyah = true;
      return;
    }
    _didJumpToInitialAyah = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final estimatedOffset = ((target - 1) * 200.0)
          .clamp(0.0, _scrollController.position.maxScrollExtent);
      _scrollController.jumpTo(estimatedOffset);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _targetAyahKey.currentContext;
        if (ctx != null && mounted) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.12,
            duration: const Duration(milliseconds: 220),
          );
        }
      });
    });
  }

  void _openSurahReplacement(int nomor, String? namaLatin) {
    context.pushReplacement(
      '/ibadah/quran/surah',
      extra: (nomor: nomor, namaLatin: namaLatin, initialAyah: null),
    );
  }

  void _showDisplaySettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _QuranDisplaySettingsSheet(),
    );
  }

  Future<void> _copyAyah(SurahSummary summary, AyahItem ayah) async {
    final buffer = StringBuffer()
      ..writeln(ayah.teksArab)
      ..writeln()
      ..writeln(ayah.teksLatin)
      ..writeln()
      ..writeln('"${ayah.teksIndonesia}"')
      ..write('(QS. ${summary.namaLatin}: ${ayah.nomorAyat})');

    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'QS. ${summary.namaLatin} ayat ${ayah.nomorAyat} disalin ke papan klip',
        ),
      ),
    );
  }

  Future<void> _markLastRead(SurahSummary summary, AyahItem ayah) async {
    await ref.read(quranProvider.notifier).saveLastRead(
          QuranLastRead(
            surahNomor: summary.nomor,
            surahNamaLatin: summary.namaLatin,
            surahNamaArab: summary.nama,
            ayahNomor: ayah.nomorAyat,
            updatedAt: DateTime.now(),
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Terakhir dibaca ditandai: ${summary.namaLatin} Ayat ${ayah.nomorAyat}',
        ),
      ),
    );
  }

  Future<void> _toggleBookmark(SurahSummary summary, AyahItem ayah) async {
    final added = await ref.read(quranProvider.notifier).toggleBookmark(
          QuranBookmark(
            surahNomor: summary.nomor,
            surahNamaLatin: summary.namaLatin,
            ayahNomor: ayah.nomorAyat,
            teksArab: ayah.teksArab,
            teksIndonesia: ayah.teksIndonesia,
            createdAt: DateTime.now(),
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added
              ? 'Ayat ${ayah.nomorAyat} ditambahkan ke Penanda'
              : 'Ayat ${ayah.nomorAyat} dihapus dari Penanda',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(surahDetailProvider(widget.nomor));
    final quranState = ref.watch(quranProvider);

    final titleText = detailAsync.maybeWhen(
      data: (d) => d.summary.namaLatin,
      orElse: () => widget.namaLatin ?? 'Surah ${widget.nomor}',
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        titleSpacing: 0,
        title: Text(
          titleText,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _showDisplaySettingsSheet,
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFFEAF8FB),
                foregroundColor: const Color(0xFF00768C),
                minimumSize: const Size(44, 34),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Aa',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const _SurahDetailSkeleton(),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded,
                    size: 46, color: Color(0xFF94A3B8)),
                const SizedBox(height: 12),
                Text(
                  'Gagal memuat surah: $err',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF475569)),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () =>
                      ref.invalidate(surahDetailProvider(widget.nomor)),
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
        ),
        data: (detail) {
          _maybeJumpToInitialAyah(detail);
          final summary = detail.summary;
          final ayat = detail.ayat;
          final bookmarkKeys = quranState.bookmarkKeys;
          final lastRead = quranState.lastRead;

          return ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            itemCount: ayat.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _SurahDecorativeHeader(summary: summary),
                );
              }
              if (index == ayat.length + 1) {
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _SurahNavFooter(
                    detail: detail,
                    onPrev: detail.prevSurahNomor == null
                        ? null
                        : () => _openSurahReplacement(
                              detail.prevSurahNomor!,
                              detail.prevSurahNamaLatin,
                            ),
                    onNext: detail.nextSurahNomor == null
                        ? null
                        : () => _openSurahReplacement(
                              detail.nextSurahNomor!,
                              detail.nextSurahNamaLatin,
                            ),
                  ),
                );
              }

              final ayah = ayat[index - 1];
              final isTarget = widget.initialAyah == ayah.nomorAyat;
              final isLastRead = lastRead?.surahNomor == summary.nomor &&
                  lastRead?.ayahNomor == ayah.nomorAyat;
              final isBookmarked =
                  bookmarkKeys.contains('${summary.nomor}_${ayah.nomorAyat}');

              return Padding(
                key: isTarget ? _targetAyahKey : null,
                padding: const EdgeInsets.only(bottom: 12),
                child: _AyahCard(
                  ayah: ayah,
                  isHighlighted: isTarget || isLastRead,
                  isLastRead: isLastRead,
                  isBookmarked: isBookmarked,
                  arabicFontSize: quranState.arabicFontSize,
                  showLatin: quranState.showLatin,
                  showTranslation: quranState.showTranslation,
                  onMarkLastRead: () => _markLastRead(summary, ayah),
                  onToggleBookmark: () => _toggleBookmark(summary, ayah),
                  onCopy: () => _copyAyah(summary, ayah),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SurahDecorativeHeader extends StatelessWidget {
  final SurahSummary summary;

  const _SurahDecorativeHeader({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF005F73), Color(0xFF0096B4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF005F73).withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            summary.nama,
            style: _safeArabicStyle(fontSize: 28, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            summary.namaLatin,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${summary.arti} • ${summary.tempatTurun} • ${summary.jumlahAyat} Ayat',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          if (summary.showHeaderBasmalah) ...[
            const SizedBox(height: 14),
            Divider(color: Colors.white.withValues(alpha: 0.25), height: 1),
            const SizedBox(height: 14),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Text(
                'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
                textAlign: TextAlign.center,
                style: _safeArabicStyle(fontSize: 24, color: Colors.white),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AyahCard extends StatelessWidget {
  final AyahItem ayah;
  final bool isHighlighted;
  final bool isLastRead;
  final bool isBookmarked;
  final double arabicFontSize;
  final bool showLatin;
  final bool showTranslation;
  final VoidCallback onMarkLastRead;
  final VoidCallback onToggleBookmark;
  final VoidCallback onCopy;

  const _AyahCard({
    required this.ayah,
    required this.isHighlighted,
    required this.isLastRead,
    required this.isBookmarked,
    required this.arabicFontSize,
    required this.showLatin,
    required this.showTranslation,
    required this.onMarkLastRead,
    required this.onToggleBookmark,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isHighlighted
              ? const Color(0xFF00768C)
              : const Color(0xFFF1F5F9),
          width: isHighlighted ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF8FB),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${ayah.nomorAyat}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF00768C),
                  ),
                ),
              ),
              if (isLastRead) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Terakhir Dibaca',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF047857),
                    ),
                  ),
                ),
              ],
              const Spacer(),
              IconButton(
                tooltip: 'Tandai Terakhir Dibaca',
                visualDensity: VisualDensity.compact,
                onPressed: onMarkLastRead,
                icon: Icon(
                  isLastRead
                      ? Icons.auto_stories_rounded
                      : Icons.auto_stories_outlined,
                  size: 19,
                  color: isLastRead
                      ? const Color(0xFF047857)
                      : const Color(0xFF64748B),
                ),
              ),
              IconButton(
                tooltip: 'Penanda',
                visualDensity: VisualDensity.compact,
                onPressed: onToggleBookmark,
                icon: Icon(
                  isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  size: 20,
                  color: isBookmarked
                      ? const Color(0xFF00768C)
                      : const Color(0xFF64748B),
                ),
              ),
              IconButton(
                tooltip: 'Salin',
                visualDensity: VisualDensity.compact,
                onPressed: onCopy,
                icon: const Icon(
                  Icons.copy_rounded,
                  size: 18,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              ayah.teksArab,
              textAlign: TextAlign.right,
              style: _safeArabicStyle(fontSize: arabicFontSize),
            ),
          ),
          if (showLatin && ayah.teksLatin.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              ayah.teksLatin,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.5,
                fontStyle: FontStyle.italic,
                color: Color(0xFF005F73),
              ),
            ),
          ],
          if (showTranslation && ayah.teksIndonesia.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              ayah.teksIndonesia,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: Color(0xFF334155),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SurahNavFooter extends StatelessWidget {
  final SurahDetail detail;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  const _SurahNavFooter({
    required this.detail,
    this.onPrev,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (onPrev != null)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: onPrev,
              icon: const Icon(Icons.chevron_left_rounded, size: 18),
              label: Text(
                detail.prevSurahNamaLatin ?? 'Sebelumnya',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF00768C),
                side: const BorderSide(color: Color(0xFFCBEBF2)),
                backgroundColor: Colors.white,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          )
        else
          const Spacer(),
        if (onPrev != null && onNext != null) const SizedBox(width: 10),
        if (onNext != null)
          Expanded(
            child: ElevatedButton.icon(
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              label: Text(
                detail.nextSurahNamaLatin ?? 'Selanjutnya',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00768C),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          )
        else
          const Spacer(),
      ],
    );
  }
}

class _QuranDisplaySettingsSheet extends ConsumerWidget {
  const _QuranDisplaySettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(quranProvider);
    final notifier = ref.read(quranProvider.notifier);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Tampilan Ayat Al-Qur\'an',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text(
                  'Ukuran Huruf Arab',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const Spacer(),
                Text(
                  '${state.arabicFontSize.round()} pt',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF00768C),
                  ),
                ),
              ],
            ),
            Slider(
              value: state.arabicFontSize,
              min: 22,
              max: 34,
              divisions: 12,
              activeColor: const Color(0xFF00768C),
              onChanged: notifier.setArabicFontSize,
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tampilkan Transliterasi Latin',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              activeTrackColor: const Color(0xFF00768C),
              value: state.showLatin,
              onChanged: notifier.toggleLatin,
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tampilkan Terjemahan Indonesia',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              activeTrackColor: const Color(0xFF00768C),
              value: state.showTranslation,
              onChanged: notifier.toggleTranslation,
            ),
          ],
        ),
      ),
    );
  }
}

class _SurahDetailSkeleton extends StatelessWidget {
  const _SurahDetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ShimmerBox(width: double.infinity, height: 150, radius: 22),
        const SizedBox(height: 14),
        ...List.generate(
          4,
          (_) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ShimmerBox(width: 44, height: 24, radius: 12),
                SizedBox(height: 14),
                ShimmerBox(width: double.infinity, height: 40, radius: 8),
                SizedBox(height: 10),
                ShimmerBox(width: 240, height: 16, radius: 4),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

TextStyle _safeArabicStyle({
  required double fontSize,
  Color color = const Color(0xFF0F172A),
}) {
  final fallback = TextStyle(
    fontSize: fontSize,
    height: 1.95,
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
      height: 1.95,
      color: color,
    ).copyWith(
      fontFamilyFallback: const ['serif', 'Noto Naskh Arabic'],
    );
  } catch (_) {
    return fallback;
  }
}
