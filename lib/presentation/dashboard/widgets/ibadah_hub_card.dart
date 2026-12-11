import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/prayer_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';

/// Kartu hub Ibadah di Dashboard User & Admin:
/// menampilkan jadwal shalat berikutnya + countdown hemat baterai + 3 akses cepat.
class IbadahHubCard extends ConsumerStatefulWidget {
  final DateTime Function()? nowProvider;
  final void Function(String route)? onNavigate;

  const IbadahHubCard({
    super.key,
    this.nowProvider,
    this.onNavigate,
  });

  @override
  ConsumerState<IbadahHubCard> createState() => _IbadahHubCardState();
}

class _IbadahHubCardState extends ConsumerState<IbadahHubCard>
    with WidgetsBindingObserver {
  Timer? _minuteTimer;
  bool _isPaused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimer();
  }

  void _startTimer() {
    _minuteTimer?.cancel();
    if (_isPaused) return;
    _minuteTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) {
        if (!mounted || _isPaused) return;
        ref.read(prayerProvider.notifier).tickNow(widget.nowProvider?.call());
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _isPaused = true;
      _minuteTimer?.cancel();
      _minuteTimer = null;
    } else if (state == AppLifecycleState.resumed) {
      _isPaused = false;
      if (mounted) {
        ref.read(prayerProvider.notifier).tickNow(widget.nowProvider?.call());
      }
      _startTimer();
    }
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _navigateTo(String route) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(route);
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prayerState = ref.watch(prayerProvider);
    final nextPrayer = prayerState.nextPrayer;
    final cityName = prayerState.selectedCity.displayName;
    final isLoadingInitial = prayerState.isLoading && nextPrayer == null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _MosqueClockBadge(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: isLoadingInitial
                                ? const Align(
                                    alignment: Alignment.centerLeft,
                                    child: ShimmerBox(
                                      width: 86,
                                      height: 15,
                                      radius: 5,
                                    ),
                                  )
                                : Text(
                                    nextPrayer != null
                                        ? '${nextPrayer.name} • ${nextPrayer.time}'
                                        : 'Jadwal Shalat',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A),
                                      letterSpacing: -0.2,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                          ),
                          const SizedBox(width: 4),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => _navigateTo('/ibadah/shalat'),
                              borderRadius: BorderRadius.circular(8),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Jadwal Lengkap',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF00768C),
                                      ),
                                    ),
                                    SizedBox(width: 1),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 15,
                                      color: Color(0xFF00768C),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      if (isLoadingInitial)
                        const ShimmerBox(width: 110, height: 18, radius: 9)
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F4FE),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                nextPrayer?.countdownLabel ?? 'Mode Offline',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF00768C),
                                ),
                              ),
                            ),
                            Text(
                              '• $cityName',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(
                height: 1,
                thickness: 1,
                color: Color(0xFFF1F5F9),
              ),
            ),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _ShortcutTile(
                      label: 'Jadwal Shalat',
                      icon: Icons.access_time_filled_rounded,
                      backgroundColor: const Color(0xFFEAF8FB),
                      borderColor: const Color(0xFFCBEBF2),
                      accentColor: const Color(0xFF00768C),
                      onTap: () => _navigateTo('/ibadah/shalat'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShortcutTile(
                      label: 'Dzikir Pagi & Petang',
                      icon: Icons.spa_rounded,
                      backgroundColor: const Color(0xFFFFF9EB),
                      borderColor: const Color(0xFFFDE68A),
                      accentColor: const Color(0xFFB45309),
                      onTap: () => _navigateTo('/ibadah/dzikir'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ShortcutTile(
                      label: 'Al-Qur\'an',
                      icon: Icons.menu_book_rounded,
                      backgroundColor: const Color(0xFFECFDF5),
                      borderColor: const Color(0xFFA7F3D0),
                      accentColor: const Color(0xFF047857),
                      onTap: () => _navigateTo('/ibadah/quran'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MosqueClockBadge extends StatelessWidget {
  const _MosqueClockBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: const Color(0xFF00768C),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Icon(
            Icons.mosque_rounded,
            color: Colors.white,
            size: 19,
          ),
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: const BoxDecoration(
                color: Color(0xFFE0F4FE),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.schedule_rounded,
                size: 8.5,
                color: Color(0xFF00768C),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color borderColor;
  final Color accentColor;
  final VoidCallback onTap;

  const _ShortcutTile({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.borderColor,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: accentColor),
              const SizedBox(height: 5),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
