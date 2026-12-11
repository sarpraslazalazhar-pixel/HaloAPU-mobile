import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/presentation/dashboard/widgets/time_greeting_text.dart';

void main() {
  Widget buildSubject(DateTime Function() nowProvider) {
    return MaterialApp(
      home: Scaffold(
        body: TimeGreetingText(nowProvider: nowProvider),
      ),
    );
  }

  group('TimeGreetingText', () {
    testWidgets('displays greeting matching morning, afternoon, late afternoon, and night',
        (tester) async {
      final samples = <DateTime, String>{
        DateTime(2026, 12, 11, 8, 30): 'Selamat pagi, ada yang bisa dibantu?',
        DateTime(2026, 12, 11, 12, 0): 'Selamat siang, ada yang bisa dibantu?',
        DateTime(2026, 12, 11, 16, 15): 'Selamat sore, ada yang bisa dibantu?',
        DateTime(2026, 12, 11, 21, 0): 'Selamat malam, ada yang bisa dibantu?',
      };

      for (final entry in samples.entries) {
        await tester.pumpWidget(buildSubject(() => entry.key));
        expect(find.text(entry.value), findsOneWidget);
      }
    });

    testWidgets('updates greeting automatically when periodic timer crosses hour boundary',
        (tester) async {
      var fakeNow = DateTime(2026, 12, 11, 10, 59);
      await tester.pumpWidget(buildSubject(() => fakeNow));
      expect(find.text('Selamat pagi, ada yang bisa dibantu?'), findsOneWidget);

      fakeNow = DateTime(2026, 12, 11, 11, 0);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Selamat siang, ada yang bisa dibantu?'), findsOneWidget);
    });

    testWidgets('updates greeting immediately when app resumes from background',
        (tester) async {
      var fakeNow = DateTime(2026, 12, 11, 14, 59);
      await tester.pumpWidget(buildSubject(() => fakeNow));
      expect(find.text('Selamat siang, ada yang bisa dibantu?'), findsOneWidget);

      fakeNow = DateTime(2026, 12, 11, 15, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(find.text('Selamat sore, ada yang bisa dibantu?'), findsOneWidget);
    });
  });
}
