import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Bar kontrol tasbih interaktif 60/120 FPS:
/// - CustomPainter circular progress ring + 7 animated sliding beads (0 image/Lottie assets)
/// - Micro-bounce 110ms saat ditekan
/// - Tombol Hitung Jari (1-tap selesai), Ulang, dan Auto-next toggle
class InteractiveTasbihBar extends StatefulWidget {
  final int currentCount;
  final int targetCount;
  final bool autoAdvance;
  final VoidCallback onTapOrb;
  final VoidCallback onCompleteWithFingers;
  final VoidCallback onReset;
  final VoidCallback onToggleAutoAdvance;

  const InteractiveTasbihBar({
    super.key,
    required this.currentCount,
    required this.targetCount,
    required this.autoAdvance,
    required this.onTapOrb,
    required this.onCompleteWithFingers,
    required this.onReset,
    required this.onToggleAutoAdvance,
  });

  @override
  State<InteractiveTasbihBar> createState() => _InteractiveTasbihBarState();
}

class _InteractiveTasbihBarState extends State<InteractiveTasbihBar>
    with TickerProviderStateMixin {
  late final AnimationController _bounceController;
  late final Animation<double> _scaleAnim;
  late final AnimationController _beadSlideController;
  late final Animation<double> _beadSlideAnim;
  late final AnimationController _ringController;

  double _previousProgress = 0.0;
  double _targetProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
    );
    _scaleAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.92), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 0.92, end: 1.0), weight: 50),
    ]).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.easeOutCubic),
    );

    _beadSlideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _beadSlideAnim = CurvedAnimation(
      parent: _beadSlideController,
      curve: Curves.easeOutCubic,
    );

    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );

    _targetProgress = _computeProgress(widget.currentCount, widget.targetCount);
    _previousProgress = _targetProgress;
  }

  double _computeProgress(int current, int target) {
    if (target <= 0) return 0.0;
    return (current / target).clamp(0.0, 1.0);
  }

  @override
  void didUpdateWidget(covariant InteractiveTasbihBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextProgress =
        _computeProgress(widget.currentCount, widget.targetCount);

    if (widget.currentCount != oldWidget.currentCount ||
        widget.targetCount != oldWidget.targetCount) {
      _previousProgress = _lerpCurrentProgress();
      _targetProgress = nextProgress;
      _ringController.forward(from: 0);

      if (widget.currentCount > oldWidget.currentCount) {
        _playTapAnimation();
      }
    }
  }

  double _lerpCurrentProgress() {
    return _previousProgress +
        (_targetProgress - _previousProgress) * _ringController.value;
  }

  void _playTapAnimation() {
    _bounceController.forward(from: 0);
    _beadSlideController.forward(from: 0);
  }

  @override
  void dispose() {
    _bounceController.dispose();
    _beadSlideController.dispose();
    _ringController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDone = widget.currentCount >= widget.targetCount;
    final progressColor =
        isDone ? const Color(0xFF10B981) : const Color(0xFF00768C);

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 7 animated sliding tasbih beads on a curved cord
              SizedBox(
                height: 26,
                width: double.infinity,
                child: AnimatedBuilder(
                  animation: _beadSlideAnim,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _TasbihBeadsPainter(
                        slideFraction: _beadSlideAnim.value,
                        stepIndex: widget.currentCount,
                        accentColor: progressColor,
                        isCompleted: isDone,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  // Left side controls: Hitung Jari + Reset
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ActionChipButton(
                          key: const Key('dzikir_hitung_jari_btn'),
                          label: '✋ Hitung Jari',
                          backgroundColor: isDone
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFFFF9EB),
                          borderColor: isDone
                              ? const Color(0xFFA7F3D0)
                              : const Color(0xFFFDE68A),
                          foregroundColor: isDone
                              ? const Color(0xFF047857)
                              : const Color(0xFFB45309),
                          onTap: isDone ? null : widget.onCompleteWithFingers,
                        ),
                        const SizedBox(height: 6),
                        _ActionChipButton(
                          key: const Key('dzikir_ulang_btn'),
                          label: '↺ Ulang',
                          backgroundColor: const Color(0xFFF8FAFC),
                          borderColor: const Color(0xFFE2E8F0),
                          foregroundColor: const Color(0xFF475569),
                          onTap: widget.currentCount > 0 ? widget.onReset : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Center circular Tasbih Orb with CustomPainter progress ring
                  ScaleTransition(
                    scale: _scaleAnim,
                    child: GestureDetector(
                      key: const Key('dzikir_tasbih_orb'),
                      onTap: widget.onTapOrb,
                      child: SizedBox(
                        width: 88,
                        height: 88,
                        child: AnimatedBuilder(
                          animation: _ringController,
                          builder: (context, child) {
                            final currentProgress = _previousProgress +
                                (_targetProgress - _previousProgress) *
                                    Curves.easeOutCubic
                                        .transform(_ringController.value);
                            return CustomPaint(
                              painter: _TasbihRingPainter(
                                progress: currentProgress,
                                activeColor: progressColor,
                                trackColor: const Color(0xFFE2E8F0),
                              ),
                              child: child,
                            );
                          },
                          child: Container(
                            margin: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: isDone
                                    ? const [
                                        Color(0xFF10B981),
                                        Color(0xFF047857),
                                      ]
                                    : const [
                                        Color(0xFF0096B4),
                                        Color(0xFF005F73),
                                      ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: progressColor.withValues(alpha: 0.28),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${widget.currentCount}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    height: 1.0,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isDone
                                      ? 'Selesai ✓'
                                      : 'dari ${widget.targetCount}',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Right side control: Auto-advance toggle + hint
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ActionChipButton(
                          key: const Key('dzikir_auto_next_btn'),
                          label: 'Auto ⏭',
                          backgroundColor: widget.autoAdvance
                              ? const Color(0xFFEAF8FB)
                              : const Color(0xFFF8FAFC),
                          borderColor: widget.autoAdvance
                              ? const Color(0xFF00768C)
                              : const Color(0xFFE2E8F0),
                          foregroundColor: widget.autoAdvance
                              ? const Color(0xFF00768C)
                              : const Color(0xFF64748B),
                          onTap: widget.onToggleAutoAdvance,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isDone
                              ? 'Target tercapai'
                              : 'Ketuk kartu atau orb',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color foregroundColor;
  final VoidCallback? onTap;

  const _ActionChipButton({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.foregroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Opacity(
      opacity: disabled ? 0.55 : 1.0,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: foregroundColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TasbihRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;

  _TasbihRingPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 3.5;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}

/// Melukis 7 butir tasbih yang bergeser halus di sepanjang tali lengkung.
class _TasbihBeadsPainter extends CustomPainter {
  final double slideFraction;
  final int stepIndex;
  final Color accentColor;
  final bool isCompleted;

  _TasbihBeadsPainter({
    required this.slideFraction,
    required this.stepIndex,
    required this.accentColor,
    required this.isCompleted,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cordPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    const startX = 16.0;
    final endX = size.width - 16.0;
    final span = (endX - startX).clamp(60.0, 600.0);
    final baseY = size.height * 0.56;

    final path = Path()
      ..moveTo(startX, baseY + 4)
      ..quadraticBezierTo(size.width / 2, baseY - 10, endX, baseY + 4);
    canvas.drawPath(path, cordPaint);

    // 7 visible beads sliding across the cord
    const beadCount = 7;
    final shift = (1.0 - slideFraction) * (1.0 / (beadCount + 1));

    for (var i = 0; i < beadCount; i++) {
      final baseT = (i + 1) / (beadCount + 1);
      final t = (baseT + shift * 0.5).clamp(0.06, 0.94);

      // Quadratic Bezier point at t
      final inv = 1.0 - t;
      final p0 = Offset(startX, baseY + 4);
      final p1 = Offset(size.width / 2, baseY - 10);
      final p2 = Offset(endX, baseY + 4);

      final x = inv * inv * p0.dx + 2 * inv * t * p1.dx + t * t * p2.dx;
      final y = inv * inv * p0.dy + 2 * inv * t * p1.dy + t * t * p2.dy;

      final isCenter = i == 3;
      final isHighlighted = ((i + stepIndex) % beadCount == 3) || isCompleted;
      final radius = isCenter ? 7.2 : 5.6;

      final beadColor = isHighlighted
          ? accentColor
          : accentColor.withValues(alpha: 0.35 + (span > 0 ? 0.05 : 0));

      final fillPaint = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: [
            Colors.white.withValues(alpha: 0.9),
            beadColor,
          ],
          stops: const [0.0, 0.72],
        ).createShader(Rect.fromCircle(center: Offset(x, y), radius: radius));

      canvas.drawCircle(Offset(x, y), radius, fillPaint);

      final borderPaint = Paint()
        ..color = accentColor.withValues(alpha: isHighlighted ? 0.85 : 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawCircle(Offset(x, y), radius, borderPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) {
    return oldDelegate.slideFraction != slideFraction ||
        oldDelegate.stepIndex != stepIndex ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isCompleted != isCompleted;
  }
}
