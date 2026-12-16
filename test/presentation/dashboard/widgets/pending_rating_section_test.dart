import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/data/repositories/csat_repository.dart';
import 'package:halo_apu_mobile/domain/models/csat_model.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/csat_provider.dart';
import 'package:halo_apu_mobile/presentation/dashboard/widgets/pending_rating_section.dart';
import 'package:halo_apu_mobile/presentation/tickets/providers/user_ticket_provider.dart';
import 'package:halo_apu_mobile/presentation/widgets/custom_bottom_nav.dart';

class FakeCsatNotifier extends StateNotifier<CsatState> implements CsatNotifier {
  FakeCsatNotifier(List<PendingCsatModel> pending)
      : super(CsatState(pendingCsats: AsyncValue.data(pending)));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUserTicketNotifier extends StateNotifier<AsyncValue<List<TicketModel>>>
    implements UserTicketNotifier {
  FakeUserTicketNotifier(List<TicketModel> tickets)
      : super(AsyncValue.data(tickets));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCsatRepository implements CsatRepository {
  _FakeCsatRepository(List<PendingCsatModel> initialPending)
      : _pending = List<PendingCsatModel>.from(initialPending);

  final List<PendingCsatModel> _pending;

  @override
  List<PendingCsatModel>? readCachedPendingIfPresent() => null;

  @override
  Future<List<PendingCsatModel>> getPendingCsat() async =>
      List<PendingCsatModel>.from(_pending);

  @override
  Future<List<CsatModel>> getCsatHistory() async => const [];

  @override
  Future<void> removePendingFromCache(String ticketId) async {
    final cleanId = CsatRepository.normalizeTicketId(ticketId);
    _pending.removeWhere((item) {
      return CsatRepository.normalizeTicketId(item.id) == cleanId ||
          CsatRepository.normalizeTicketId(item.ticketId) == cleanId;
    });
  }

  @override
  Future<bool> submitCsat(String ticketId, int rating, String? comment) async {
    await removePendingFromCache(ticketId);
    return true;
  }
}

void main() {
  testWidgets('PendingRatingSection(isAdmin: true) displays pending CSAT from csatProvider only',
      (tester) async {
    final pendingItem = PendingCsatModel(
      id: '101',
      ticketId: 'TKT-0101',
      ticketTitle: 'Permintaan Kabel LAN',
      category: 'IT Support',
      completedAt: '2026-11-13T10:00:00Z',
    );
    final incomingUnitTicket = TicketModel(
      id: '999',
      title: 'Tiket Unit Masuk',
      description: 'Tiket orang lain',
      category: 'Umum',
      status: TicketStatus.solved,
      createdAt: DateTime(2026, 11, 13),
      requesterName: 'Karyawan',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          csatProvider.overrideWith((_) => FakeCsatNotifier([pendingItem])),
          userTicketProvider.overrideWith((_) => FakeUserTicketNotifier([incomingUnitTicket])),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: PendingRatingSection(isAdmin: true),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('Menunggu Penilaian'), findsOneWidget);
    expect(find.text('Permintaan Kabel LAN'), findsOneWidget);
    expect(find.text('Tiket Unit Masuk'), findsNothing);
  });

  testWidgets('PendingRatingSection(isAdmin: true) stays hidden when pending CSAT is empty even if userTicketProvider has solved tickets',
      (tester) async {
    final incomingUnitTicket = TicketModel(
      id: '999',
      title: 'Tiket Unit Masuk',
      description: 'Tiket orang lain',
      category: 'Umum',
      status: TicketStatus.solved,
      createdAt: DateTime(2026, 11, 13),
      requesterName: 'Karyawan',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          csatProvider.overrideWith((_) => FakeCsatNotifier(const [])),
          userTicketProvider.overrideWith((_) => FakeUserTicketNotifier([incomingUnitTicket])),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: PendingRatingSection(isAdmin: true),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('Menunggu Penilaian'), findsNothing);
    expect(find.text('Tiket Unit Masuk'), findsNothing);
  });

  testWidgets('PendingRatingSection(isAdmin: false) stays hidden when pending CSAT is empty even if userTicketProvider has solved tickets',
      (tester) async {
    final solvedUserTicket = TicketModel(
      id: '160-864-583',
      title: 'test',
      description: 'Sudah dinilai',
      category: 'Support SDM',
      status: TicketStatus.solved,
      createdAt: DateTime(2026, 11, 17),
      requesterName: 'Pemohon',
      csat: null,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          csatProvider.overrideWith((_) => FakeCsatNotifier(const [])),
          userTicketProvider.overrideWith((_) => FakeUserTicketNotifier([solvedUserTicket])),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: PendingRatingSection(isAdmin: false),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('Menunggu Penilaian'), findsNothing);
    expect(find.text('160-864-583'), findsNothing);
  });

  test('CsatNotifier.markTicketRated immediately removes matching ticket regardless of hyphens',
      () async {
    final repo = _FakeCsatRepository([
      PendingCsatModel(
        id: '160864583',
        ticketId: '160-864-583',
        ticketTitle: 'test',
        category: 'Support SDM',
        completedAt: '2026-11-17T08:00:00Z',
      ),
      PendingCsatModel(
        id: '222333444',
        ticketId: '222-333-444',
        ticketTitle: 'Tiket Lain',
        category: 'IT Support',
        completedAt: '2026-11-18T08:00:00Z',
      ),
    ]);
    final notifier = CsatNotifier(repo);
    await Future<void>.delayed(Duration.zero);

    expect(notifier.state.pendingCsats.valueOrNull?.length, 2);

    await notifier.markTicketRated('160-864-583');

    final remaining = notifier.state.pendingCsats.valueOrNull ?? [];
    expect(remaining.length, 1);
    expect(remaining.first.id, '222333444');
  });

  testWidgets('PendingRatingSection card clears UserBottomNav + FAB on iPhone bottom inset and renders full header',
      (tester) async {
    Future<void> pumpAndVerifyWidth(double width) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);

      final pendingItem = PendingCsatModel(
        id: '160864583',
        ticketId: '160-864-583',
        ticketTitle: 'test',
        category: 'Support SDM',
        completedAt: '2026-11-17T08:00:00Z',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            csatProvider.overrideWith((_) => FakeCsatNotifier([pendingItem])),
            userTicketProvider.overrideWith((_) => FakeUserTicketNotifier(const [])),
          ],
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                viewPadding: const EdgeInsets.only(bottom: 34),
                padding: const EdgeInsets.only(bottom: 34),
              ),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                extendBody: true,
                body: SingleChildScrollView(
                  controller: scrollController,
                  padding: EdgeInsets.only(bottom: bottomNavScrollClearance(context)),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 620),
                      PendingRatingSection(),
                    ],
                  ),
                ),
                bottomNavigationBar: const UserBottomNav(currentIndex: 0),
                floatingActionButton: CustomFloatingActionButton(
                  icon: Icons.add,
                  onPressed: () {},
                ),
                floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      scrollController.jumpTo(scrollController.position.maxScrollExtent);
      await tester.pumpAndSettle();

      expect(find.text('Menunggu Penilaian'), findsOneWidget);
      expect(find.text('Beri Nilai'), findsOneWidget);

      final titleText = tester.widget<Text>(find.text('Menunggu Penilaian'));
      final titleRect = tester.getRect(find.text('Menunggu Penilaian'));
      final badgeRect = tester.getRect(find.text('1 Tiket'));
      final viewAllRect = tester.getRect(find.text('Lihat Semua'));
      expect(titleText.maxLines, 1);
      // Tanpa Spacer pemakan ruang, judul + badge memakai seluruh ruang sebelum 'Lihat Semua'
      expect(badgeRect.left, greaterThanOrEqualTo(titleRect.right));
      expect(viewAllRect.left, greaterThan(badgeRect.right));

      final beriNilaiRect = tester.getRect(find.text('Beri Nilai'));
      final fabRect = tester.getRect(find.byType(CustomFloatingActionButton));
      final navRect = tester.getRect(find.byType(UserBottomNav));

      expect(beriNilaiRect.bottom, lessThan(fabRect.top));
      expect(beriNilaiRect.bottom, lessThan(navRect.top));
    }

    addTearDown(tester.view.reset);
    await pumpAndVerifyWidth(390);
    await pumpAndVerifyWidth(320);
  });
}
