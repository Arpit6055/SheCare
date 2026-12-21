// Buddy Hop on screen: opened from the buddy in the ring, plays with one
// finger, pauses, ends kindly, keeps the best score, meets the Android
// accessibility guidelines, and offers a breathing minute.

import 'package:avela/domain.dart';
import 'package:avela/game/breathe_page.dart';
import 'package:avela/game/buddy_hop_page.dart';
import 'package:avela/main.dart';
import 'package:avela/ui/scope.dart';
import 'package:avela/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_goldens/support.dart' show FakeVault, mockChannels, Fixtures;

void main() {
  setUp(mockChannels);

  Widget shell(FakeVault v, {Brightness b = Brightness.light}) => StatefulBuilder(
    builder: (context, setState) => MaterialApp(
      theme: buildTheme(b),
      home: AppScope(
        logs: [...v.store],
        settings: Map<String, dynamic>.from(v.prefs),
        vault: v,
        refresh: () async => setState(() {}),
        lock: () {},
        child: Shell(hasPin: false, onBiometric: (_) async {}),
      ),
    ),
  );

  testWidgets('the buddy in the ring opens the game; tap to hop; pause; leave', (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final v = FakeVault(logs: Fixtures.many());
    await t.pumpWidget(shell(v));
    await t.pumpAndSettle();
    final h = t.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('^Play Buddy Hop with')), findsOneWidget);
    h.dispose();
    await t.tap(find.byType(BuddyPeek));
    await t.pumpAndSettle();
    expect(find.text('Buddy Hop'), findsOneWidget);
    expect(find.text('Lively'), findsOneWidget);
    await t.tap(find.text('Start'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Start'), findsNothing);
    // Hop: press and release anywhere.
    await t.tapAt(const Offset(200, 500));
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.byTooltip('Pause'));
    await t.pump();
    expect(find.text('Paused'), findsOneWidget);
    await t.tap(find.text('Keep playing'));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('Paused'), findsNothing);
    await t.tap(find.byTooltip('Back to Today'));
    await t.pumpAndSettle();
    expect(find.byType(BuddyHopPage), findsNothing);
  });

  testWidgets('a run ends kindly and the best score is saved', (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final v = FakeVault(logs: Fixtures.many());
    await t.pumpWidget(shell(v));
    await t.pumpAndSettle();
    await t.tap(find.byType(BuddyPeek));
    await t.pumpAndSettle();
    expect(find.text('Start'), findsOneWidget);
    await t.tap(find.text('Start'));
    // Never hop: three bumps end the run.
    for (var i = 0; i < 400 && find.text('Play again').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Play again'), findsOneWidget);
    expect(find.textContaining('caught'), findsOneWidget);
    expect(find.textContaining('game over', findRichText: true), findsNothing);
    await t.pump(const Duration(milliseconds: 100));
    expect((v.prefs['hopBest'] as num?) ?? 0, greaterThan(0));
    expect(v.prefs['hopPace'], 'lively');
    // Breathe for a minute from the end card.
    await t.tap(find.textContaining('Breathe with'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(BreathePage), findsOneWidget);
    expect(find.text('Breathe in…'), findsOneWidget);
    await t.pump(breatheIn + const Duration(milliseconds: 200));
    expect(find.text('And slowly out…'), findsOneWidget);
    for (var i = 0; i < 62; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('Nicely done.'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('accessibility: game start and end cards, ${b.name} ${scale}x at 360x640', (t) async {
        t.view.physicalSize = const Size(360, 640);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearAllTestValues);
        final h = t.ensureSemantics();
        final v = FakeVault(logs: [DailyLog(date: '2020-01-01')]);
        await t.pumpWidget(MaterialApp(
          theme: buildTheme(b),
          home: AppScope(logs: v.store, settings: const {}, vault: v, refresh: () async {}, lock: () {}, child: const BuddyHopPage(seed: 1)),
        ));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(t, meetsGuideline(textContrastGuideline));
        h.dispose();
      });
    }
  }
}
