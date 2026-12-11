import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';

/// Kualitas koneksi aktif agar UI bisa memberi umpan balik saat sinyal lemah/offline.
enum NetworkQuality { online, slow, offline }

/// State sinkron global yang dapat dibaca layer network (Dio) tanpa BuildContext/Ref.
class NetworkStatus {
  static bool isOnline = true;
  static NetworkQuality quality = NetworkQuality.online;
  static final ValueNotifier<NetworkQuality> qualityNotifier =
      ValueNotifier<NetworkQuality>(NetworkQuality.online);

  static void setConnectivityOnline(bool online) {
    isOnline = online;
    final next = online
        ? (quality == NetworkQuality.offline ? NetworkQuality.online : quality)
        : NetworkQuality.offline;
    _updateQuality(next);
  }

  static void reportFastSuccess() {
    if (!isOnline) {
      isOnline = true;
    }
    _updateQuality(NetworkQuality.online);
  }

  static void reportSlowOrWeakSignal() {
    if (!isOnline) {
      _updateQuality(NetworkQuality.offline);
      return;
    }
    _updateQuality(NetworkQuality.slow);
  }

  static void _updateQuality(NetworkQuality next) {
    if (quality == next && qualityNotifier.value == next) return;
    quality = next;
    qualityNotifier.value = next;
  }

  @visibleForTesting
  static void resetForTest() {
    isOnline = true;
    _updateQuality(NetworkQuality.online);
  }
}

class ConnectivityNotifier extends StateNotifier<bool> {
  final Future<void> Function()? _onQueueSynced;

  ConnectivityNotifier({Future<void> Function()? onQueueSynced})
      : _onQueueSynced = onQueueSynced,
        super(true) {
    _initConnectivity();
  }

  Future<void> _flushPendingIfAny() async {
    final synced = await PendingTicketService().processQueue();
    if (synced > 0) {
      await _onQueueSynced?.call();
    }
  }

  Future<void> _initConnectivity() async {
    try {
      final initialResults = await Connectivity().checkConnectivity();
      final isOnline = !initialResults.contains(ConnectivityResult.none);
      NetworkStatus.setConnectivityOnline(isOnline);
      if (mounted) state = isOnline;
      if (isOnline) {
        await _flushPendingIfAny();
      }
    } catch (_) {}

    Connectivity().onConnectivityChanged.listen(
      (results) async {
        final online = !results.contains(ConnectivityResult.none);
        final wasOffline = !state;
        NetworkStatus.setConnectivityOnline(online);
        if (mounted) state = online;
        if (online && (wasOffline || PendingTicketService().pendingCount > 0)) {
          await _flushPendingIfAny();
        }
      },
      onError: (_) {
        // Platform tanpa konektivitas (mis. widget test) — abaikan
      },
    );
  }

  /// Pengecekan konektivitas manual ketika pengguna menekan tombol "Muat Ulang".
  Future<bool> checkNow() async {
    try {
      final results = await Connectivity().checkConnectivity();
      final isOnline = !results.contains(ConnectivityResult.none);
      NetworkStatus.setConnectivityOnline(isOnline);
      if (mounted) state = isOnline;
      if (isOnline && PendingTicketService().pendingCount > 0) {
        await _flushPendingIfAny();
      }
      return isOnline;
    } catch (_) {
      return state;
    }
  }
}

final connectivityProvider = StateNotifierProvider<ConnectivityNotifier, bool>(
  (ref) => ConnectivityNotifier(),
);

class NetworkQualityNotifier extends StateNotifier<NetworkQuality> {
  NetworkQualityNotifier() : super(NetworkStatus.quality) {
    NetworkStatus.qualityNotifier.addListener(_sync);
  }

  void _sync() {
    if (mounted) {
      state = NetworkStatus.qualityNotifier.value;
    }
  }

  @override
  void dispose() {
    NetworkStatus.qualityNotifier.removeListener(_sync);
    super.dispose();
  }
}

final networkQualityProvider =
    StateNotifierProvider<NetworkQualityNotifier, NetworkQuality>(
  (ref) => NetworkQualityNotifier(),
);

class PendingTicketCountNotifier extends StateNotifier<int> {
  PendingTicketCountNotifier()
      : super(PendingTicketService.pendingCountNotifier.value) {
    PendingTicketService.pendingCountNotifier.addListener(_sync);
  }

  void _sync() {
    if (mounted) {
      state = PendingTicketService.pendingCountNotifier.value;
    }
  }

  @override
  void dispose() {
    PendingTicketService.pendingCountNotifier.removeListener(_sync);
    super.dispose();
  }
}

final pendingTicketCountProvider =
    StateNotifierProvider<PendingTicketCountNotifier, int>(
  (ref) => PendingTicketCountNotifier(),
);
