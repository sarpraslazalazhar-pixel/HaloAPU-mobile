import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';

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
  static const Duration retryInterval = Duration(seconds: 45);

  final Future<void> Function()? _onQueueSynced;
  Timer? _retryTimer;

  ConnectivityNotifier({Future<void> Function()? onQueueSynced})
      : _onQueueSynced = onQueueSynced,
        super(true) {
    PendingTicketService.queueNotifier.addListener(_onQueueChanged);
    _initConnectivity();
  }

  /// Konstruktor khusus unit/widget test agar tidak memanggil EventChannel `connectivity_plus`.
  @visibleForTesting
  ConnectivityNotifier.forTest({
    bool initialOnline = false,
    Future<void> Function()? onQueueSynced,
  })  : _onQueueSynced = onQueueSynced,
        super(initialOnline) {
    PendingTicketService.queueNotifier.addListener(_onQueueChanged);
  }

  void _onQueueChanged() {
    if (!mounted) return;
    _syncRetryTimer();
  }

  void _syncRetryTimer() {
    final shouldRetryPeriodically =
        mounted && state && PendingTicketService().hasRetryableItems;
    if (!shouldRetryPeriodically) {
      _retryTimer?.cancel();
      _retryTimer = null;
      return;
    }
    if (_retryTimer != null && _retryTimer!.isActive) return;
    _retryTimer = Timer.periodic(retryInterval, (_) async {
      if (!mounted || !state || !PendingTicketService().hasRetryableItems) {
        _syncRetryTimer();
        return;
      }
      await _flushPendingIfAny();
    });
  }

  Future<void> _flushPendingIfAny() async {
    final synced = await PendingTicketService().processQueue();
    if (synced > 0) {
      await _onQueueSynced?.call();
    }
    _syncRetryTimer();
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
    _syncRetryTimer();

    Connectivity().onConnectivityChanged.listen(
      (results) async {
        final online = !results.contains(ConnectivityResult.none);
        final wasOffline = !state;
        NetworkStatus.setConnectivityOnline(online);
        if (mounted) state = online;
        _syncRetryTimer();
        if (online && (wasOffline || PendingTicketService().hasRetryableItems)) {
          await _flushPendingIfAny();
        }
      },
      onError: (_) {
        // Platform tanpa konektivitas (mis. widget test) — abaikan
      },
    );
  }

  /// Pengecekan konektivitas manual atau saat app kembali aktif (`resumed`).
  Future<bool> checkNow() async {
    try {
      final results = await Connectivity().checkConnectivity();
      final isOnline = !results.contains(ConnectivityResult.none);
      NetworkStatus.setConnectivityOnline(isOnline);
      if (mounted) state = isOnline;
      _syncRetryTimer();
      if (isOnline && PendingTicketService().hasRetryableItems) {
        await _flushPendingIfAny();
      }
      return isOnline;
    } catch (_) {
      return state;
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _retryTimer = null;
    PendingTicketService.queueNotifier.removeListener(_onQueueChanged);
    super.dispose();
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

class PendingTicketsNotifier extends StateNotifier<List<PendingTicketItem>> {
  PendingTicketsNotifier()
      : super(PendingTicketService.queueNotifier.value) {
    PendingTicketService.queueNotifier.addListener(_sync);
  }

  void _sync() {
    if (mounted) {
      state = PendingTicketService.queueNotifier.value;
    }
  }

  @override
  void dispose() {
    PendingTicketService.queueNotifier.removeListener(_sync);
    super.dispose();
  }
}

final pendingTicketsProvider =
    StateNotifierProvider<PendingTicketsNotifier, List<PendingTicketItem>>(
  (ref) => PendingTicketsNotifier(),
);
