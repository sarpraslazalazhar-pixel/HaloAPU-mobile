import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/dzikir_item_model.dart';
import 'package:halo_apu_mobile/presentation/ibadah/dzikir/widgets/interactive_tasbih_bar.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/dzikir_provider.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/prayer_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';

class DzikirScreen extends ConsumerStatefulWidget {
  const DzikirScreen({super.key});

  @override
  ConsumerState<DzikirScreen> createState() => _DzikirScreenState();
}

class _DzikirScreenState extends ConsumerState<DzikirScreen> {
  late final PageController _pageController;
  final Map<int, GlobalKey> _chipKeys = {};
  Timer? _autoAdvanceTimer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cachedToday = ref.read(prayerProvider).todaySchedule;
      ref
          .read(dzikirProvider.notifier)
          .syncPeriodWithCurrentTime(latestSchedule: cachedToday);
    });
  }

  @override
  void dispose() {
    _autoAdvanceTimer?.cancel();
    _chipKeys.clear();
    _pageController.dispose();
    super.dispose();
  }

  GlobalKey _chipKeyFor(int index) {
    return _chipKeys.putIfAbsent(index, () => GlobalKey());
  }

  void _scrollActiveChipIntoView(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chipCtx = _chipKeys[index]?.currentContext;
      if (chipCtx != null) {
        Scrollable.ensureVisible(
          chipCtx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _triggerHaptics(DzikirTapOutcome outcome, bool enabled) {
    if (!enabled || !outcome.incremented) return;
    if (outcome.justCompleted) {
      HapticFeedback.mediumImpact();
    } else if (outcome.isMilestone) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  void _scheduleAutoAdvanceIfNeeded(
      DzikirTapOutcome outcome, DzikirState state) {
    _autoAdvanceTimer?.cancel();
    if (!outcome.justCompleted || !state.autoAdvance) return;
    if (state.currentIndex >= state.items.length - 1) return;

    _autoAdvanceTimer = Timer(const Duration(milliseconds: 450), () {
      if (!mounted || !_pageController.hasClients) return;
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _handleTapIncrement() {
    final notifier = ref.read(dzikirProvider.notifier);
    final outcome = notifier.incrementCurrent();
    final updatedState = ref.read(dzikirProvider);
    _triggerHaptics(outcome, updatedState.hapticsEnabled);
    _scheduleAutoAdvanceIfNeeded(outcome, updatedState);
  }

  void _handleCompleteWithFingers() {
    final notifier = ref.read(dzikirProvider.notifier);
    final outcome = notifier.completeCurrentWithFingers();
    final updatedState = ref.read(dzikirProvider);
    _triggerHaptics(outcome, updatedState.hapticsEnabled);
    _scheduleAutoAdvanceIfNeeded(outcome, updatedState);
  }

  void _jumpToPage(int index) {
    _autoAdvanceTimer?.cancel();
    ref.read(dzikirProvider.notifier).setCurrentIndex(index);
    _scrollActiveChipIntoView(index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _switchPeriod(DzikirPeriod period) {
    _autoAdvanceTimer?.cancel();
    ref.read(dzikirProvider.notifier).switchPeriod(period);
    _scrollActiveChipIntoView(0);
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  void _showDisplaySettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _DzikirDisplaySettingsSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dzikirProvider);
    final notifier = ref.read(dzikirProvider.notifier);
    final currentItem = state.currentItem;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        titleSpacing: 0,
        title: const Text(
          'Dzikir Pagi & Petang',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        actions: [
          IconButton(
            tooltip: state.hapticsEnabled
                ? 'Matikan Getar Haptik'
                : 'Aktifkan Getar Haptik',
            onPressed: notifier.toggleHaptics,
            icon: Icon(
              state.hapticsEnabled
                  ? Icons.vibration_rounded
                  : Icons.phonelink_erase_rounded,
              color: state.hapticsEnabled
                  ? const Color(0xFF00768C)
                  : const Color(0xFF94A3B8),
              size: 21,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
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
      body: Column(
        children: [
          // Attribution banner + segmented switch + progress + quick jump chips
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF9EB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.menu_book_rounded,
                          size: 15, color: Color(0xFFB45309)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Susunan Ustadz Yazid bin Abdul Qadir Jawas',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF92400E),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _PeriodSegmentedSwitch(
                  activePeriod: state.period,
                  onSelect: _switchPeriod,
                ),
                if (state.items.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${state.completedCount} dari ${state.items.length} selesai',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF00768C),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '${state.period == DzikirPeriod.pagi ? 'Pagi' : 'Petang'} • ${state.currentIndex + 1}/${state.items.length}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (state.todaySchedule != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      state.period == DzikirPeriod.pagi
                          ? 'Otomatis sesuai Subuh (${state.todaySchedule!.subuh}) – Ashar (${state.todaySchedule!.ashar})'
                          : 'Otomatis mulai Ashar (${state.todaySchedule!.ashar}) – Subuh',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: state.sessionProgress,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFE2E8F0),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        state.isAllCompleted
                            ? const Color(0xFF10B981)
                            : const Color(0xFF00768C),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var index = 0; index < state.items.length; index++) ...[
                          if (index > 0) const SizedBox(width: 6),
                          Builder(
                            builder: (ctx) {
                              final item = state.items[index];
                              final isDone = state.isItemDone(item);
                              final isActive = index == state.currentIndex;
                              final shortLabel =
                                  item.shortTitleFor(state.period);

                              return GestureDetector(
                                key: _chipKeyFor(index),
                                onTap: () => _jumpToPage(index),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 11, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isDone
                                        ? const Color(0xFF10B981)
                                        : isActive
                                            ? const Color(0xFF00768C)
                                            : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(999),
                                    border: isActive && isDone
                                        ? Border.all(
                                            color: const Color(0xFF065F46),
                                            width: 1.5,
                                          )
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '${index + 1}. $shortLabel',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: (isDone || isActive)
                                              ? Colors.white
                                              : const Color(0xFF475569),
                                        ),
                                      ),
                                      if (isDone) ...[
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.check_rounded,
                                          size: 13,
                                          color: Colors.white,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (state.isAllCompleted)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF6EE7B7)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_rounded,
                      color: Color(0xFF047857), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Alhamdulillah, seluruh dzikir ${state.period == DzikirPeriod.pagi ? 'pagi' : 'petang'} hari ini telah selesai dibaca.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF065F46),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: state.isLoading
                ? const _DzikirLoadingSkeleton()
                : state.errorMessage != null && state.items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline_rounded,
                                  size: 44, color: Color(0xFF94A3B8)),
                              const SizedBox(height: 12),
                              Text(
                                state.errorMessage!,
                                textAlign: TextAlign.center,
                                style:
                                    const TextStyle(color: Color(0xFF475569)),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () =>
                                    notifier.loadPeriod(state.period),
                                child: const Text('Muat Ulang'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : PageView.builder(
                        controller: _pageController,
                        itemCount: state.items.length,
                        onPageChanged: (index) {
                          _autoAdvanceTimer?.cancel();
                          notifier.setCurrentIndex(index);
                          _scrollActiveChipIntoView(index);
                        },
                        itemBuilder: (context, index) {
                          final item = state.items[index];
                          final count = state.countFor(item.id);
                          return _DzikirReadingCard(
                            item: item,
                            index: index,
                            totalItems: state.items.length,
                            period: state.period,
                            currentCount: count,
                            arabicFontSize: state.arabicFontSize,
                            showLatin: state.showLatin,
                            showTranslation: state.showTranslation,
                            showReferenceAndVirtue:
                                state.showReferenceAndVirtue,
                            onTapCard: _handleTapIncrement,
                          );
                        },
                      ),
          ),
          if (currentItem != null)
            InteractiveTasbihBar(
              currentCount: state.countFor(currentItem.id),
              targetCount: currentItem.targetCount,
              autoAdvance: state.autoAdvance,
              onTapOrb: _handleTapIncrement,
              onCompleteWithFingers: _handleCompleteWithFingers,
              onReset: notifier.resetCurrentItem,
              onToggleAutoAdvance: notifier.toggleAutoAdvance,
            ),
        ],
      ),
    );
  }
}

class _PeriodSegmentedSwitch extends StatelessWidget {
  final DzikirPeriod activePeriod;
  final ValueChanged<DzikirPeriod> onSelect;

  const _PeriodSegmentedSwitch({
    required this.activePeriod,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              label: 'Dzikir Pagi',
              icon: Icons.wb_sunny_rounded,
              selected: activePeriod == DzikirPeriod.pagi,
              onTap: () => onSelect(DzikirPeriod.pagi),
            ),
          ),
          Expanded(
            child: _SegmentButton(
              label: 'Dzikir Petang',
              icon: Icons.nights_stay_rounded,
              selected: activePeriod == DzikirPeriod.petang,
              onTap: () => onSelect(DzikirPeriod.petang),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF00768C) : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: const Color(0xFF00768C).withValues(alpha: 0.2),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : const Color(0xFF64748B),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DzikirReadingCard extends StatelessWidget {
  final DzikirItem item;
  final int index;
  final int totalItems;
  final DzikirPeriod period;
  final int currentCount;
  final double arabicFontSize;
  final bool showLatin;
  final bool showTranslation;
  final bool showReferenceAndVirtue;
  final VoidCallback onTapCard;

  const _DzikirReadingCard({
    required this.item,
    required this.index,
    required this.totalItems,
    required this.period,
    required this.currentCount,
    required this.arabicFontSize,
    required this.showLatin,
    required this.showTranslation,
    required this.showReferenceAndVirtue,
    required this.onTapCard,
  });

  @override
  Widget build(BuildContext context) {
    final isDone = currentCount >= item.targetCount;
    final itemTitle = item.titleFor(period);
    final itemCountNote = item.countNoteFor(period);
    final arabicText = item.arabicFor(period);
    final latinText = item.latinFor(period);
    final translationText = item.translationFor(period);
    final isPagi = period == DzikirPeriod.pagi;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTapCard,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDone
                  ? const Color(0xFF6EE7B7)
                  : const Color(0xFFE2E8F0),
              width: isDone ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF8FB),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'No. ${index + 1}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF00768C),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      item.category,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isPagi
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isPagi ? 'Pagi' : 'Petang',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isPagi
                            ? const Color(0xFFB45309)
                            : const Color(0xFF4338CA),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDone
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFFF9EB),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isDone
                          ? 'Selesai (${item.targetCount}x)'
                          : 'Dibaca ${item.targetCount}x',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isDone
                            ? const Color(0xFF047857)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                itemTitle,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              ),
              if (itemCountNote != null && itemCountNote.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  itemCountNote,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF00768C),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    arabicText,
                    textAlign: TextAlign.right,
                    style: _safeArabicStyle(fontSize: arabicFontSize),
                  ),
                ),
              ),
              if (showLatin && latinText.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  latinText,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.55,
                    fontStyle: FontStyle.italic,
                    color: Color(0xFF005F73),
                  ),
                ),
              ],
              if (showTranslation && translationText.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  translationText,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: Color(0xFF334155),
                  ),
                ),
              ],
              if (showReferenceAndVirtue &&
                  (item.reference.isNotEmpty || item.virtue.isNotEmpty)) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF8FB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFCBEBF2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.virtue.isNotEmpty) ...[
                        const Text(
                          'Faedah & Keutamaan',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF005F73),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.virtue,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.5,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ],
                      if (item.reference.isNotEmpty) ...[
                        if (item.virtue.isNotEmpty) const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.verified_outlined,
                                size: 14, color: Color(0xFF00768C)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item.reference,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF00768C),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DzikirDisplaySettingsSheet extends ConsumerWidget {
  const _DzikirDisplaySettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dzikirProvider);
    final notifier = ref.read(dzikirProvider.notifier);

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
              'Pengaturan Tampilan Bacaan',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 14),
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
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tampilkan Dalil & Faedah',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              activeTrackColor: const Color(0xFF00768C),
              value: state.showReferenceAndVirtue,
              onChanged: notifier.toggleReferenceAndVirtue,
            ),
          ],
        ),
      ),
    );
  }
}

class _DzikirLoadingSkeleton extends StatelessWidget {
  const _DzikirLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ShimmerBox(width: 56, height: 24, radius: 12),
                  SizedBox(width: 8),
                  ShimmerBox(width: 84, height: 24, radius: 12),
                ],
              ),
              SizedBox(height: 14),
              ShimmerBox(width: 200, height: 20, radius: 6),
              SizedBox(height: 18),
              ShimmerBox(width: double.infinity, height: 110, radius: 14),
              SizedBox(height: 14),
              ShimmerBox(width: double.infinity, height: 48, radius: 8),
            ],
          ),
        ),
      ],
    );
  }
}

TextStyle _safeArabicStyle({required double fontSize}) {
  final fallback = TextStyle(
    fontSize: fontSize,
    height: 1.95,
    color: const Color(0xFF0F172A),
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
      color: const Color(0xFF0F172A),
    ).copyWith(
      fontFamilyFallback: const ['serif', 'Noto Naskh Arabic'],
    );
  } catch (_) {
    return fallback;
  }
}
