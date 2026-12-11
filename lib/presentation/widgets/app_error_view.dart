import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/data/api/network_resilience.dart';

/// Tampilan error terpusat.
///
/// - `fullPage: true` → halaman penuh (dipakai `GoRouter.errorBuilder`).
/// - `fullPage: false` → kartu ringkas untuk `ErrorWidget.builder`, aman
///   dirender di dalam subtree sempit tanpa overflow.
class AppErrorView extends StatelessWidget {
  final Object? error;
  final VoidCallback? onRetry;
  final VoidCallback? onLogin;
  final bool fullPage;

  const AppErrorView({
    super.key,
    this.error,
    this.onRetry,
    this.onLogin,
    this.fullPage = true,
  });

  bool get _isNetworkIssue => NetworkResilience.isNetworkFailure(error);

  String get _title => _isNetworkIssue
      ? 'Koneksi Terputus / Sinyal Lemah'
      : 'Terjadi Kendala Tampilan';

  IconData get _icon => _isNetworkIssue
      ? Icons.wifi_off_rounded
      : Icons.error_outline_rounded;

  String get _message {
    if (_isNetworkIssue) {
      return 'Periksa koneksi internet Anda lalu tekan Muat Ulang untuk menyinkronkan data.';
    }
    return kDebugMode
        ? '$error'
        : 'Sesi akun Anda telah berakhir atau tampilan memerlukan pembaruan. Silakan masuk kembali.';
  }

  @override
  Widget build(BuildContext context) {
    return fullPage ? _buildPage(context) : _buildInline(context);
  }

  Widget _buildInline(BuildContext context) {
    return Material(
      color: AppTheme.lightBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Slot bisa sangat sempit (mis. pengganti satu item di dalam Row).
          final tiny = constraints.maxHeight < 72 || constraints.maxWidth < 140;
          return Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: tiny
                    ? Icon(_icon, color: AppTheme.danger, size: 28)
                    : SizedBox(
                        width: (onRetry != null || onLogin != null) ? 260 : 200,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _icon,
                              color: _isNetworkIssue
                                  ? AppTheme.warning
                                  : AppTheme.danger,
                              size: 32,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _title,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            if (kDebugMode || _isNetworkIssue) ...[
                              const SizedBox(height: 4),
                              Text(
                                _message,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10.5, color: AppTheme.slateGrey, height: 1.35),
                              ),
                            ],
                            if (onRetry != null) ...[
                              const SizedBox(height: 14),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: onRetry,
                                  icon: const Icon(Icons.refresh_rounded, size: 18),
                                  label: const Text('Muat Ulang'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.oceanWater,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 42),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 0,
                                  ),
                                ),
                              ),
                            ],
                            if (onLogin != null) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: onLogin,
                                  icon: const Icon(Icons.login_rounded, size: 18),
                                  label: const Text('Masuk ke Akun'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.brilliantBlue,
                                    minimumSize: const Size(0, 42),
                                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPage(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.lightBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0x1F00B8D9), Color(0x1F0066FF)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0x3300B8D9)),
                      ),
                      child: Icon(
                        _isNetworkIssue
                            ? Icons.wifi_off_rounded
                            : Icons.report_gmailerrorred_rounded,
                        size: 46,
                        color: _isNetworkIssue
                            ? AppTheme.warning
                            : AppTheme.danger,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    _title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isNetworkIssue
                        ? 'Periksa koneksi internet Anda lalu tekan Muat Ulang untuk menyinkronkan data.'
                        : 'Maaf, halaman ini gagal dimuat. Coba muat ulang; jika masih berlanjut, masuk kembali ke akun Anda.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, height: 1.5, color: AppTheme.slateGrey),
                  ),
                  if (kDebugMode) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        _message,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, height: 1.4, color: Color(0xFF475569)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 26),
                  ElevatedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    label: const Text('Muat Ulang'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.oceanWater,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onLogin,
                    icon: const Icon(Icons.login_rounded, size: 20),
                    label: const Text('Masuk ke Akun'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.brilliantBlue,
                      minimumSize: const Size.fromHeight(52),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
