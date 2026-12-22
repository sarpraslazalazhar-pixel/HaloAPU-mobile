import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:halo_apu_mobile/core/services/session_manager.dart';
import 'package:halo_apu_mobile/core/storage/secure_storage_helper.dart';
import 'package:halo_apu_mobile/presentation/splash/splash_screen.dart';
import 'package:halo_apu_mobile/presentation/auth/login_screen.dart';
import 'package:halo_apu_mobile/presentation/auth/forgot_password_screen.dart';
import 'package:halo_apu_mobile/presentation/dashboard/user_dashboard_screen.dart';
import 'package:halo_apu_mobile/presentation/dashboard/admin_dashboard_screen.dart';
import 'package:halo_apu_mobile/presentation/help/help_screen.dart';
import 'package:halo_apu_mobile/presentation/help/contact_admin_screen.dart';
import 'package:halo_apu_mobile/presentation/tickets/user_ticket_list_screen.dart';
import 'package:halo_apu_mobile/presentation/tickets/admin_ticket_list_screen.dart';
import 'package:halo_apu_mobile/presentation/tickets/user_ticket_detail_screen.dart';
import 'package:halo_apu_mobile/presentation/tickets/admin_ticket_detail_screen.dart';
import 'package:halo_apu_mobile/presentation/tickets/create_ticket_screen.dart';
import 'package:halo_apu_mobile/presentation/ratings/rating_history_screen.dart';
import 'package:halo_apu_mobile/presentation/notifications/notification_screen.dart';
import 'package:halo_apu_mobile/presentation/profile/profile_screen.dart';
import 'package:halo_apu_mobile/presentation/profile/edit_profile_screen.dart';
import 'package:halo_apu_mobile/presentation/profile/change_password_screen.dart';
import 'package:halo_apu_mobile/presentation/settings/admin_settings_screen.dart';
import 'package:halo_apu_mobile/presentation/profile/providers/user_profile_provider.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/presentation/cleaning/cleaning_checklist_screen.dart';
import 'package:halo_apu_mobile/presentation/cleaning/cleaning_monitor_screen.dart';
import 'package:halo_apu_mobile/presentation/cleaning/cleaning_qr_scanner_screen.dart';
import 'package:halo_apu_mobile/presentation/cleaning/ob_dashboard_screen.dart';
import 'package:halo_apu_mobile/presentation/dashboard/monitor_screen.dart';
import 'package:halo_apu_mobile/presentation/ibadah/dzikir/dzikir_screen.dart';
import 'package:halo_apu_mobile/presentation/ibadah/quran/quran_detail_screen.dart';
import 'package:halo_apu_mobile/presentation/ibadah/quran/quran_list_screen.dart';
import 'package:halo_apu_mobile/presentation/ibadah/shalat/prayer_schedule_screen.dart';
import 'package:halo_apu_mobile/presentation/widgets/app_error_view.dart';

Page<void> _fadeSlidePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 350),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
    child: child,
  );
}

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/splash',
  refreshListenable: SessionManager.instance,
  redirect: (context, state) async {
    // 1. Fast-path: Biarkan /splash langsung lewat tanpa menunggu secure storage!
    if (state.matchedLocation == '/splash') {
      return null;
    }

    final isPublicRoute = state.matchedLocation == '/login' ||
        state.matchedLocation == '/forgot-password' ||
        state.matchedLocation == '/help' ||
        state.matchedLocation == '/contact-admin';

    final token = await SafeSecureStorage.read('auth_token');
    final isAuth = token != null && token.isNotEmpty;

    // 2. Jika sudah punya sesi login dan membuka /login, langsung ke dashboard
    if (isAuth && state.matchedLocation == '/login') {
      final role = await SafeSecureStorage.read('user_role');
      if (role == 'admin') {
        final rawUser = await SafeSecureStorage.read('user_data');
        if (rawUser != null && rawUser.isNotEmpty) {
          try {
            final parsed = jsonDecode(rawUser);
            if (parsed is Map &&
                parsed['roles'] is List &&
                (parsed['roles'] as List).contains('ob')) {
              return '/cleaning/ob';
            }
          } catch (_) {}
        }
        return '/dashboard/admin';
      } else {
        return '/dashboard/user';
      }
    }

    // 3. Jika belum login dan mencoba mengakses rute terlindungi -> arahkan ke /login
    if (!isAuth && !isPublicRoute) {
      return '/login';
    }

    return null;
  },
  routes: [
    GoRoute(
      path: '/splash',
      pageBuilder: (context, state) => _fadeSlidePage(state, const SplashScreen()),
    ),
    GoRoute(
      path: '/login',
      pageBuilder: (context, state) => _fadeSlidePage(state, const LoginScreen()),
    ),
    GoRoute(
      path: '/forgot-password',
      pageBuilder: (context, state) {
        final isAdmin = state.extra as bool? ??
            state.uri.queryParameters['role'] == 'admin' ||
            state.uri.queryParameters['is_admin'] == 'true';
        return _fadeSlidePage(state, ForgotPasswordScreen(initialIsAdmin: isAdmin));
      },
    ),
    GoRoute(
      path: '/help',
      pageBuilder: (context, state) => _fadeSlidePage(state, const HelpScreen()),
    ),
    GoRoute(
      path: '/contact-admin',
      pageBuilder: (context, state) => _fadeSlidePage(state, const ContactAdminScreen()),
    ),
    GoRoute(
      path: '/dashboard/user',
      pageBuilder: (context, state) => _fadeSlidePage(state, const UserDashboardScreen()),
    ),
    GoRoute(
      path: '/dashboard/admin',
      pageBuilder: (context, state) => _fadeSlidePage(state, const AdminDashboardScreen()),
    ),
    GoRoute(
      path: '/tickets',
      pageBuilder: (context, state) {
        final filter = state.extra as String? ?? state.uri.queryParameters['filter'];
        return _fadeSlidePage(state, UserTicketListScreen(initialFilter: filter));
      },
    ),
    GoRoute(
      path: '/tickets/user',
      pageBuilder: (context, state) {
        final filter = state.extra as String? ?? state.uri.queryParameters['filter'];
        return _fadeSlidePage(state, UserTicketListScreen(initialFilter: filter));
      },
    ),
    GoRoute(
      path: '/tickets/admin',
      pageBuilder: (context, state) {
        final filter = state.extra as String? ?? state.uri.queryParameters['filter'];
        final tab = state.uri.queryParameters['tab'];
        return _fadeSlidePage(state, AdminTicketListScreen(initialFilter: filter, initialTab: tab));
      },
    ),
    GoRoute(
      path: '/tickets/user/detail',
      pageBuilder: (context, state) {
        final ticket = state.extra as TicketModel;
        return _fadeSlidePage(state, UserTicketDetailScreen(ticket: ticket));
      },
    ),
    GoRoute(
      path: '/tickets/detail',
      pageBuilder: (context, state) {
        final ticket = state.extra as TicketModel;
        return _fadeSlidePage(state, UserTicketDetailScreen(ticket: ticket));
      },
    ),
    GoRoute(
      path: '/tickets/admin/detail',
      pageBuilder: (context, state) {
        final ticket = state.extra as TicketModel;
        return _fadeSlidePage(state, AdminTicketDetailScreen(ticket: ticket));
      },
    ),
    GoRoute(
      path: '/tickets/create',
      pageBuilder: (context, state) {
        final initialPendingTicket =
            state.extra is PendingTicketItem ? state.extra as PendingTicketItem : null;
        final initialLocationNote = state.extra is Map
            ? (state.extra as Map)['initialLocationNote']?.toString()
            : null;
        return _fadeSlidePage(
          state,
          CreateTicketScreen(
            initialPendingTicket: initialPendingTicket,
            initialLocationNote: initialLocationNote,
          ),
        );
      },
    ),
    GoRoute(
      path: '/ratings/history',
      pageBuilder: (context, state) => _fadeSlidePage(state, const RatingHistoryScreen()),
    ),
    GoRoute(
      path: '/ratings/admin',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const RatingHistoryScreen(isAdmin: true)),
    ),
    GoRoute(
      path: '/notifications',
      pageBuilder: (context, state) => _fadeSlidePage(state, const NotificationScreen()),
    ),
    GoRoute(
      path: '/notifications/admin',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const NotificationScreen(isAdmin: true)),
    ),
    GoRoute(
      path: '/settings/admin',
      pageBuilder: (context, state) => _fadeSlidePage(state, const AdminSettingsScreen()),
    ),
    GoRoute(
      path: '/settings/edit-admin',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, EditProfileScreen(profileProvider: adminProfileProvider)),
    ),
    GoRoute(
      path: '/profile',
      pageBuilder: (context, state) => _fadeSlidePage(state, const ProfileScreen()),
    ),
    GoRoute(
      path: '/profile/edit',
      pageBuilder: (context, state) => _fadeSlidePage(state, const EditProfileScreen()),
    ),
    GoRoute(
      path: '/profile/change-password',
      pageBuilder: (context, state) => _fadeSlidePage(state, const ChangePasswordScreen()),
    ),
    GoRoute(
      path: '/monitor',
      pageBuilder: (context, state) => _fadeSlidePage(state, const MonitorScreen()),
    ),
    GoRoute(
      path: '/cleaning/ob',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const ObDashboardScreen()),
    ),
    GoRoute(
      path: '/cleaning/scan',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const CleaningQrScannerScreen()),
    ),
    GoRoute(
      path: '/cleaning/checklist',
      pageBuilder: (context, state) {
        final scanResult = state.extra as CleaningScanResult;
        return _fadeSlidePage(
          state,
          CleaningChecklistScreen(scanResult: scanResult),
        );
      },
    ),
    GoRoute(
      path: '/cleaning/monitor',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const CleaningMonitorScreen()),
    ),
    GoRoute(
      path: '/ibadah/shalat',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const PrayerScheduleScreen()),
    ),
    GoRoute(
      path: '/ibadah/dzikir',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const DzikirScreen()),
    ),
    GoRoute(
      path: '/ibadah/quran',
      pageBuilder: (context, state) =>
          _fadeSlidePage(state, const QuranListScreen()),
    ),
    GoRoute(
      path: '/ibadah/quran/surah',
      pageBuilder: (context, state) {
        final extra = state.extra;
        int nomor = 1;
        String? namaLatin;
        int? initialAyah;

        if (extra is ({int nomor, String? namaLatin, int? initialAyah})) {
          nomor = extra.nomor;
          namaLatin = extra.namaLatin;
          initialAyah = extra.initialAyah;
        } else if (extra is int) {
          nomor = extra;
        } else if (extra is Map) {
          nomor = (extra['nomor'] as num?)?.toInt() ?? 1;
          namaLatin = extra['namaLatin'] as String?;
          initialAyah = (extra['initialAyah'] as num?)?.toInt();
        } else {
          nomor = int.tryParse(state.uri.queryParameters['nomor'] ?? '') ?? 1;
        }

        return _fadeSlidePage(
          state,
          QuranDetailScreen(
            nomor: nomor,
            namaLatin: namaLatin,
            initialAyah: initialAyah,
          ),
        );
      },
    ),
  ],
  errorBuilder: (context, state) => AppErrorView(
    error: state.error?.toString(),
    onRetry: () => appRouter.go('/splash'),
    onLogin: () {
      SessionManager.instance.forceReLogin();
    },
  ),
);
