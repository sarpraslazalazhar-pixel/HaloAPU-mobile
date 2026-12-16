import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/data/repositories/csat_repository.dart';
import 'package:halo_apu_mobile/domain/models/csat_model.dart';

class CsatState {
  final AsyncValue<List<PendingCsatModel>> pendingCsats;
  final AsyncValue<List<CsatModel>> csatHistory;

  CsatState({
    this.pendingCsats = const AsyncValue.loading(),
    this.csatHistory = const AsyncValue.loading(),
  });

  CsatState copyWith({
    AsyncValue<List<PendingCsatModel>>? pendingCsats,
    AsyncValue<List<CsatModel>>? csatHistory,
  }) {
    return CsatState(
      pendingCsats: pendingCsats ?? this.pendingCsats,
      csatHistory: csatHistory ?? this.csatHistory,
    );
  }
}

class CsatNotifier extends StateNotifier<CsatState> {
  final CsatRepository _repository;

  CsatNotifier(this._repository) : super(_buildInitialState(_repository)) {
    fetchData();
  }

  static CsatState _buildInitialState(CsatRepository repository) {
    final cachedPending = repository.readCachedPendingIfPresent();
    if (cachedPending != null) {
      return CsatState(pendingCsats: AsyncValue.data(cachedPending));
    }
    return CsatState();
  }

  Future<void> fetchData() async {
    fetchPendingCsat();
    fetchCsatHistory();
  }

  Future<void> fetchPendingCsat() async {
    if (!state.pendingCsats.hasValue) {
      state = state.copyWith(pendingCsats: const AsyncValue.loading());
    }
    try {
      final pending = await _repository.getPendingCsat();
      state = state.copyWith(pendingCsats: AsyncValue.data(pending));
    } catch (e, stack) {
      if (!state.pendingCsats.hasValue) {
        state = state.copyWith(pendingCsats: AsyncValue.error(e, stack));
      }
    }
  }

  Future<void> fetchCsatHistory() async {
    if (!state.csatHistory.hasValue) {
      state = state.copyWith(csatHistory: const AsyncValue.loading());
    }
    try {
      final history = await _repository.getCsatHistory();
      state = state.copyWith(csatHistory: AsyncValue.data(history));
    } catch (e, stack) {
      if (!state.csatHistory.hasValue) {
        state = state.copyWith(csatHistory: AsyncValue.error(e, stack));
      }
    }
  }

  Future<void> markTicketRated(String ticketId) async {
    final cleanId = CsatRepository.normalizeTicketId(ticketId);
    final current = state.pendingCsats.valueOrNull;
    if (current != null && cleanId.isNotEmpty) {
      final filtered = current.where((p) {
        final pid = CsatRepository.normalizeTicketId(p.id);
        final ptid = CsatRepository.normalizeTicketId(p.ticketId);
        return pid != cleanId && ptid != cleanId;
      }).toList();
      state = state.copyWith(pendingCsats: AsyncValue.data(filtered));
    }
    await _repository.removePendingFromCache(ticketId);
    await Future.wait([
      fetchPendingCsat(),
      fetchCsatHistory(),
    ]);
  }

  Future<bool> submitCsat(String ticketId, int rating, String? komentar) async {
    try {
      final success = await _repository.submitCsat(ticketId, rating, komentar);
      if (success) {
        await markTicketRated(ticketId);
        return true;
      }
      return false;
    } catch (e) {
      rethrow;
    }
  }
}

final csatProvider = StateNotifierProvider<CsatNotifier, CsatState>((ref) {
  return CsatNotifier(ref.watch(csatRepositoryProvider));
});
