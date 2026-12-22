import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/config/app_flavor.dart';
import 'package:halo_apu_mobile/core/storage/secure_storage_helper.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/core/services/attachment_service.dart';
import 'package:halo_apu_mobile/core/services/session_manager.dart';
import 'package:halo_apu_mobile/data/repositories/profile_repository.dart';
import 'package:halo_apu_mobile/presentation/profile/providers/user_profile_provider.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _logoScaleAnimation;
  late Animation<double> _logoFadeAnimation;
  late Animation<double> _glowAnimation;
  late Animation<Offset> _textSlideAnimation;
  late Animation<double> _textFadeAnimation;
  late Animation<double> _taglineFadeAnimation;

  Timer? _safetyTimer;
  String? _targetRoute;
  bool _isInitCompleted = false;
  bool _isNavigated = false;
  @override
  void initState() {
    super.initState();

    // 1. Controller durasi ~2600ms (2.6 detik) sesuai preferensi animasi 2-3 detik
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );

    // 2. Staggered Animations:
    // Phase 1: Logo Scale & Fade (0.0 -> 0.45)
    _logoScaleAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.45, curve: Curves.easeOutBack),
      ),
    );

    _logoFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.35, curve: Curves.easeIn),
      ),
    );

    // Glow pulse animation
    _glowAnimation = Tween<double>(begin: 0.3, end: 0.8).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.2, 0.8, curve: Curves.easeInOut),
      ),
    );

    // Phase 2: Title "HALO APU" Slide & Fade (0.35 -> 0.70)
    _textSlideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.5),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.35, 0.70, curve: Curves.easeOutCubic),
      ),
    );

    _textFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.35, 0.7, curve: Curves.easeIn),
      ),
    );

    // Phase 3: Tagline Fade (0.55 -> 0.90)
    _taglineFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.55, 0.90, curve: Curves.easeIn),
      ),
    );

    // 3. Jalankan inisialisasi & lazy loading data di latar belakang
    _startParallelInit();
    _controller.forward();

    // Safety fallback: pastikan berpindah maksimal dalam 3.2 detik apa pun yang terjadi
    _safetyTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted && !_isNavigated) {
        _isNavigated = true;
        _isInitCompleted = true;
        context.go(_targetRoute ?? '/login');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Pre-cache asset gambar agar langsung tampil instan tanpa flicker
    precacheImage(const AssetImage('assets/images/splash_logo.png'), context);
  }

  /// Pengecekan sesi & validasi token dilakukan paralel bersamaan dengan animasi
  Future<void> _startParallelInit() async {
    try {
      final results = await Future.wait<String?>([
        SafeSecureStorage.read('auth_token'),
        SafeSecureStorage.read('user_role'),
        SafeSecureStorage.read('user_data'),
      ]);
      final token = results[0];
      final role = results[1];
      final rawUserData = results[2];
      final isAuth = token != null && token.isNotEmpty;

      if (isAuth) {
        AttachmentService.setCachedToken(token);
        bool isObRole = false;
        if (role == 'admin' && rawUserData != null && rawUserData.isNotEmpty) {
          try {
            final decoded = jsonDecode(rawUserData);
            if (decoded is Map &&
                decoded['roles'] is List &&
                (decoded['roles'] as List).contains('ob')) {
              isObRole = true;
            }
          } catch (_) {}
        }
        // Tetapkan target dashboard segera agar _safetyTimer tidak membuang user ke /login saat jaringan lambat
        _targetRoute = role == 'admin'
            ? (isObRole ? '/cleaning/ob' : '/dashboard/admin')
            : '/dashboard/user';

        final profileRepo = ref.read(profileRepositoryProvider);
        Map<String, dynamic>? profileRes;
        try {
          profileRes = await profileRepo.getProfile().timeout(const Duration(seconds: 2));
        } catch (e) {
          debugPrint('Profile fetch timeout/error during splash: $e');
        }

        if (profileRes != null && profileRes['statusCode'] == 401) {
          // Token kadaluarsa secara eksplisit -> bersihkan sesi aktif & arahkan ke login
          await SessionManager.instance.handleSessionExpired(
            reason: profileRes['message']?.toString(),
            navigate: false,
          );
          _targetRoute = '/login';
        } else {
          SessionManager.instance.notifyLoginSuccess();
          if (profileRes != null && profileRes['success'] == true) {
            if (role == 'admin') {
              ref.read(adminProfileProvider.notifier).refresh();
            } else {
              ref.read(userProfileProvider.notifier).refresh();
            }
          }
        }
      } else {
        _targetRoute = '/login';
      }
    } catch (_) {
      _targetRoute ??= '/login';
    } finally {
      _isInitCompleted = true;
      _checkAndNavigate();
    }
  }

  void _checkAndNavigate() {
    if (_isNavigated) return;
    if (_isInitCompleted && _controller.isCompleted) {
      _navigateToTarget();
    } else {
      _controller.addStatusListener((status) {
        if (status == AnimationStatus.completed && _isInitCompleted) {
          _navigateToTarget();
        }
      });
    }
  }

  void _navigateToTarget() {
    if (!mounted || _isNavigated) return;
    _isNavigated = true;
    _safetyTimer?.cancel();
    context.go(_targetRoute ?? '/login');
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF00B8D9), // Ocean Water
              Color(0xFF0066FF), // Brilliant Blue
              Color(0xFF0A2540), // Deep Midnight Navy
            ],
            stops: [0.0, 0.6, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // Background ambient shapes
            Positioned(
              top: -60,
              right: -60,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
            ),
            Positioned(
              bottom: -80,
              left: -40,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.oceanWater.withValues(alpha: 0.15),
                ),
              ),
            ),

            // Main Content
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Animated Logo with Glow Aura
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return Transform.scale(
                        scale: _logoScaleAnimation.value,
                        child: Opacity(
                          opacity: _logoFadeAnimation.value,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Glow Circle
                              Container(
                                width: 140,
                                height: 140,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.white.withValues(
                                        alpha: _glowAnimation.value * 0.4,
                                      ),
                                      blurRadius: 40,
                                      spreadRadius: 10,
                                    ),
                                    BoxShadow(
                                      color: AppTheme.oceanWater.withValues(
                                        alpha: _glowAnimation.value * 0.5,
                                      ),
                                      blurRadius: 60,
                                      spreadRadius: 20,
                                    ),
                                  ],
                                ),
                              ),

                              // Splash Logo Image with Shadow
                              Container(
                                width: 135,
                                height: 135,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.25),
                                      blurRadius: 30,
                                      offset: const Offset(0, 12),
                                    ),
                                  ],
                                ),
                                child: Image.asset(
                                  'assets/images/splash_logo.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (context, error, stackTrace) {
                                    return const Icon(
                                      Icons.support_agent_rounded,
                                      size: 80,
                                      color: Colors.white,
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 32),

                  // Animated Title "HALO APU"
                  SlideTransition(
                    position: _textSlideAnimation,
                    child: FadeTransition(
                      opacity: _textFadeAnimation,
                      child: const Column(
                        children: [
                          Text(
                            'HALO APU',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 2.0,
                              shadows: [
                                Shadow(
                                  color: Colors.black26,
                                  offset: Offset(0, 4),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Layanan Helpdesk & Ticketing',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFE2E8F0),
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Footer Version
            Positioned(
              bottom: 36,
              left: 0,
              right: 0,
              child: FadeTransition(
                opacity: _taglineFadeAnimation,
                child: Center(
                  child: Column(
                    children: [
                      Container(
                        width: 32,
                        height: 3,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'VERSI ${FlavorConfig.appVersion} • © 2026 Al Azhar peduli',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
