import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/services/pending_cleaning_service.dart';
import 'package:halo_apu_mobile/data/repositories/cleaning_repository.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_monitor_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_schedule_model.dart';

class CleaningTodayNotifier
    extends StateNotifier<AsyncValue<CleaningTodayResponse>> {
  final CleaningRepository _repo;

  CleaningTodayNotifier(this._repo) : super(const AsyncValue.loading()) {
    fetch();
  }

  Future<void> fetch({String? date}) async {
    state = const AsyncValue.loading();
    final res = await _repo.getMyToday(date: date);
    if (!mounted) return;
    if (res['success'] == true && res['data'] is CleaningTodayResponse) {
      state = AsyncValue.data(res['data'] as CleaningTodayResponse);
    } else {
      state = AsyncValue.error(
        res['message']?.toString() ?? 'Gagal memuat jadwal kebersihan.',
        StackTrace.current,
      );
    }
  }
}

final cleaningTodayProvider = StateNotifierProvider<CleaningTodayNotifier,
    AsyncValue<CleaningTodayResponse>>(
  (ref) => CleaningTodayNotifier(ref.watch(cleaningRepositoryProvider)),
);

typedef CleaningMonitorFilter = ({
  String date,
  String? status,
  String? search,
});

final cleaningMonitorProvider = FutureProvider.autoDispose
    .family<CleaningMonitorResponse, CleaningMonitorFilter>(
  (ref, filter) async {
    final repo = ref.watch(cleaningRepositoryProvider);
    final res = await repo.getMonitor(
      date: filter.date,
      status: filter.status,
      search: filter.search,
    );
    if (res['success'] == true && res['data'] is CleaningMonitorResponse) {
      return res['data'] as CleaningMonitorResponse;
    }
    throw Exception(
      res['message']?.toString() ?? 'Gagal memuat data monitoring kebersihan.',
    );
  },
);

final pendingCleaningCountProvider = Provider<int>((ref) {
  return PendingCleaningService.pendingCountNotifier.value;
});
