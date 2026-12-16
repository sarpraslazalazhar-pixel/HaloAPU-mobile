import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_flavor.dart';
import '../../core/storage/secure_storage_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/biometric_service.dart';
import '../../core/services/auth_service.dart';
import '../../domain/models/user_profile_model.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/custom_bottom_nav.dart';
import '../widgets/entrance_animation.dart';
import '../widgets/app_avatar.dart';
import '../widgets/notification_status_sheet.dart';
import 'providers/user_profile_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'widgets/circular_crop_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);

    return Scaffold(
      backgroundColor: AppTheme.lightBg,
      body: CustomScrollView(
        slivers: [
          // Gradient SliverAppBar
          SliverAppBar(
            expandedHeight: 295,
            pinned: true,
            elevation: 0,
            backgroundColor: AppTheme.brilliantBlue,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              background: _ProfileHeroHeader(
                profile: profile,
                onAvatarTap: () => _pickAndUploadAvatar(
                  context,
                  ref,
                ),
              ),
              collapseMode: CollapseMode.pin,
            ),
            title: const Text(
              'Profil',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: Colors.white,
              ),
            ),
            centerTitle: false,
          ),

          // Body content
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              bottomNavScrollClearance(context),
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Contact info card
                EntranceAnimation(
                  child: _ContactInfoCard(profile: profile),
                ),
                const SizedBox(height: 20),

                // AKUN & KEAMANAN
                const EntranceAnimation(
                  delay: Duration(milliseconds: 80),
                  child: _SectionLabel(label: 'AKUN & KEAMANAN'),
                ),
                const SizedBox(height: 8),
                EntranceAnimation(
                  delay: const Duration(milliseconds: 120),
                  child: _MenuSection(
                    items: [
                      _MenuItem(
                        icon: Icons.edit_outlined,
                        color: AppTheme.oceanWater,
                        title: 'Edit Profil',
                        subtitle: 'Ubah nama, email, dan nomor HP',
                        onTap: () => context.push('/profile/edit'),
                      ),
                      _MenuItem(
                        icon: Icons.lock_outline_rounded,
                        color: AppTheme.brilliantBlue,
                        title: 'Ubah Kata Sandi',
                        subtitle: 'Ganti kata sandi akun Anda',
                        onTap: () => context.push('/profile/change-password'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const EntranceAnimation(
                  delay: Duration(milliseconds: 200),
                  child: _BiometricSection(),
                ),
                const SizedBox(height: 20),

                // BANTUAN & INFORMASI
                const EntranceAnimation(
                  delay: Duration(milliseconds: 260),
                  child: _SectionLabel(label: 'BANTUAN & INFORMASI'),
                ),
                const SizedBox(height: 8),
                EntranceAnimation(
                  delay: const Duration(milliseconds: 300),
                  child: FutureBuilder<String>(
                    future: AppUpdateService.instance.getFormattedCurrentVersion(),
                    initialData: 'v${FlavorConfig.appVersion}',
                    builder: (context, snapshot) {
                      final versionLabel = snapshot.data ?? 'v${FlavorConfig.appVersion}';
                      return _MenuSection(
                        items: [
                          _MenuItem(
                            icon: Icons.help_outline_rounded,
                            color: AppTheme.oceanWater,
                            title: 'Pusat Bantuan & FAQ',
                            subtitle: 'Panduan penggunaan dan tanya jawab',
                            onTap: () => context.push('/help'),
                          ),
                          _MenuItem(
                            icon: Icons.support_agent_rounded,
                            color: AppTheme.brilliantBlue,
                            title: 'Hubungi Admin',
                            subtitle: 'Kontak WhatsApp, email, dan pesan tiket',
                            onTap: () => context.push('/contact-admin'),
                          ),
                          _MenuItem(
                            icon: Icons.notifications_active_outlined,
                            color: AppTheme.oceanWater,
                            title: 'Status & Pengaturan Notifikasi',
                            subtitle: 'Izin notifikasi, layanan latar belakang, & uji notif',
                            onTap: () => NotificationStatusSheet.show(context),
                          ),
                          _MenuItem(
                            icon: Icons.system_update_rounded,
                            color: AppTheme.oceanWater,
                            title: 'Cek Pembaruan',
                            subtitle: 'Versi terpasang: $versionLabel',
                            onTap: () => AppUpdateDialog.checkAndShow(
                              context,
                              manual: true,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),

                // AKUN (danger zone)
                const EntranceAnimation(
                  delay: Duration(milliseconds: 360),
                  child: _SectionLabel(label: 'ZONA AKUN'),
                ),
                const SizedBox(height: 8),
                EntranceAnimation(
                  delay: const Duration(milliseconds: 400),
                  child: _MenuSection(
                    items: [
                      _MenuItem(
                        icon: Icons.logout_rounded,
                        color: AppTheme.danger,
                        title: 'Keluar',
                        subtitle: 'Akhiri sesi akun Anda',
                        onTap: () => _confirmLogout(context),
                        isDanger: true,
                      ),
                      _MenuItem(
                        icon: Icons.pause_circle_outline_rounded,
                        color: AppTheme.danger,
                        title: 'Nonaktifkan Akun',
                        subtitle: 'Keluar dan bekukan akses tanpa menghapus data',
                        onTap: () => _confirmDeactivateAccount(context, ref),
                        isDanger: true,
                      ),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
      extendBody: true,
      bottomNavigationBar: const UserBottomNav(currentIndex: 3),
      floatingActionButton: CustomFloatingActionButton(
        icon: Icons.add,
        onPressed: () => context.push('/tickets/create'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Keluar dari akun?'),
        content: const Text('Anda akan kembali ke halaman masuk.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.danger,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      var dialogOpen = true;
      final rootNav = Navigator.of(context, rootNavigator: true);
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      ).whenComplete(() => dialogOpen = false);

      try {
        final authService = AuthService();
        await authService.logout();
      } finally {
        if (dialogOpen && rootNav.mounted && rootNav.canPop()) {
          dialogOpen = false;
          rootNav.pop();
        }
      }

      if (!context.mounted) return;
      context.go('/login');
    }
  }

  Future<void> _confirmDeactivateAccount(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Nonaktifkan akun?'),
        content: const Text(
          'Anda akan keluar. Tiket dan riwayat chat tetap tersimpan. Hubungi admin untuk mengaktifkan akun kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.danger,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Nonaktifkan'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      var dialogOpen = true;
      final rootNav = Navigator.of(context, rootNavigator: true);
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      ).whenComplete(() => dialogOpen = false);

      final Map<String, dynamic> result;
      try {
        result = await ref.read(userProfileProvider.notifier).deactivateAccount();
      } finally {
        if (dialogOpen && rootNav.mounted && rootNav.canPop()) {
          dialogOpen = false;
          rootNav.pop();
        }
      }
      if (!context.mounted) return;

      if (result['success'] == true) {
        await AuthService().clearLocalSession();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(result['message'] ?? 'Akun berhasil dinonaktifkan'),
            backgroundColor: AppTheme.danger,
          ),
        );
        context.go('/login');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(result['message'] ?? 'Gagal menonaktifkan akun'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    }
  }

  Future<void> _pickAndUploadAvatar(BuildContext context, WidgetRef ref) async {
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Ganti Foto Profil',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.oceanWater.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.photo_library_rounded, color: AppTheme.oceanWater),
              ),
              title: const Text('Pilih dari Galeri'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.oceanWater.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded, color: AppTheme.oceanWater),
              ),
              title: const Text('Ambil Foto'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null || !context.mounted) return;

    final image = await picker.pickImage(source: source, imageQuality: 100);
    if (image == null || !context.mounted) return;

    final bytes = await image.readAsBytes();
    if (!context.mounted) return;

    final croppedBytes = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(
        builder: (ctx) => CircularCropScreen(imageBytes: bytes),
      ),
    );

    if (croppedBytes == null || !context.mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Mengunggah foto profil...'),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final result = await ref.read(userProfileProvider.notifier).uploadAvatar(croppedBytes);
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      if (result['success'] == true) {
        ref.invalidate(userProfileProvider);
        ref.invalidate(adminProfileProvider);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Foto profil berhasil diperbarui'),
              backgroundColor: AppTheme.oceanWater,
            ),
          );
        }
      } else {
        final errorMsg = result['message']?.toString() ?? 'Gagal mengunggah foto profil';
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(errorMsg),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Terjadi kesalahan: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

// ─── Hero header (gradient background) ───────────────────────────────────────

class _ProfileHeroHeader extends StatelessWidget {
  final UserProfile profile;
  final VoidCallback onAvatarTap;

  const _ProfileHeroHeader({
    required this.profile,
    required this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight;
    return Container(
      decoration: const BoxDecoration(gradient: AppTheme.primaryGradient),
      padding: EdgeInsets.fromLTRB(20, topPadding + 8, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Avatar with camera badge
          Stack(
            alignment: Alignment.center,
            children: [
              // White ring
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
              AppAvatar(
                name: profile.name.isNotEmpty ? profile.name : 'Pengguna',
                imageUrl: profile.avatarUrl,
                radius: 37,
                showBorder: false,
                onTap: onAvatarTap,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: GestureDetector(
                  onTap: onAvatarTap,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.camera_alt_rounded,
                      size: 15,
                      color: AppTheme.brilliantBlue,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Name
          Text(
            profile.name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '@${profile.username}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 8),
          // Position & division badges
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (profile.position.isNotEmpty)
                _BadgeChip(label: profile.position),
              if (profile.division.isNotEmpty)
                _BadgeChip(label: profile.division),
            ],
          ),
        ],
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  final String label;
  const _BadgeChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ─── Contact info card ────────────────────────────────────────────────────────

class _ContactInfoCard extends StatelessWidget {
  final UserProfile profile;
  const _ContactInfoCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    final rows = <_InfoRow>[];
    if (profile.email.isNotEmpty) {
      rows.add(_InfoRow(
        icon: Icons.email_outlined,
        label: 'Email',
        value: profile.email,
      ));
    }
    if (profile.phone.isNotEmpty) {
      rows.add(_InfoRow(
        icon: Icons.phone_outlined,
        label: 'Telepon',
        value: profile.phone,
      ));
    }
    if (profile.department.isNotEmpty) {
      rows.add(_InfoRow(
        icon: Icons.corporate_fare_rounded,
        label: 'Departemen',
        value: profile.department,
      ));
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 52, endIndent: 16, color: Colors.grey.shade100),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppTheme.slateGrey),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: const TextStyle(fontSize: 14, color: Colors.black87),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section label ────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppTheme.slateGrey,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

// ─── Biometric section ────────────────────────────────────────────────────────

class _BiometricSection extends StatefulWidget {
  const _BiometricSection();

  @override
  State<_BiometricSection> createState() => _BiometricSectionState();
}

class _BiometricSectionState extends State<_BiometricSection> {
  final BiometricService _service = BiometricService();
  bool _enabled = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await _service.isEnabled();
    if (mounted) setState(() => _enabled = enabled);
    _loading = false;
  }

  Future<String?> _promptPassword(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Konfirmasi Password', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan kata sandi Anda untuk mengaktifkan login biometrik:',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'Kata Sandi Akun',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                prefixIcon: const Icon(Icons.lock_outline),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.oceanWater,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _onChanged(bool value) async {
    if (value) {
      final supported = await _service.canAuthenticate();
      if (!supported) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Perangkat tidak mendukung biometrik')),
          );
        }
        return;
      }
      final ok = await _service.authenticate();
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Verifikasi biometrik gagal')),
          );
        }
        return;
      }

      final userDataStr = await SafeSecureStorage.read('user_data') ?? '{}';
      String name = 'Pengguna';
      String email = '';
      try {
        final decoded = jsonDecode(userDataStr);
        name = decoded['name'] ?? decoded['username'] ?? 'Pengguna';
        email = decoded['email'] ?? decoded['username'] ?? '';
      } catch (_) {}

      var password = await SafeSecureStorage.read('biometric_user_password');
      if (password == null || password.isEmpty) {
        if (mounted) {
          final entered = await _promptPassword(context);
          if (entered == null || entered.isEmpty) return;
          password = entered;
        }
      }

      if (password != null && password.isNotEmpty) {
        await _service.setEnabled(true);
        await _service.saveBiometricCredentials(
          email: email,
          password: password,
          name: name,
          role: 'user',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Kunci & login biometrik aktif!')),
          );
        }
      }
    } else {
      await _service.setEnabled(false);
      await _service.clearBiometricSession();
    }
    if (mounted) setState(() => _enabled = value);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.brilliantBlue.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.fingerprint, color: AppTheme.brilliantBlue, size: 22),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kunci & Login Biometrik',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Kunci aplikasi & masuk cepat dengan sidik jari / Face ID',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            Switch(
              value: _enabled,
              onChanged: _loading ? null : _onChanged,
              activeThumbColor: AppTheme.brilliantBlue,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Menu section & item ──────────────────────────────────────────────────────

class _MenuSection extends StatelessWidget {
  final List<_MenuItem> items;

  const _MenuSection({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 60,
                endIndent: 16,
                color: Colors.grey.shade100,
              ),
            items[i],
          ],
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isDanger;

  const _MenuItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isDanger = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDanger ? AppTheme.danger : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: Colors.grey.shade400,
            ),
          ],
        ),
      ),
    );
  }
}
