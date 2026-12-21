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
import 'package:flutter/services.dart';
import 'package:avela/game/hop_postcards.dart';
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
    await t.tap(find.text('Play'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Play'), findsNothing);
    expect(find.text('Tap anywhere to hop'), findsOneWidget);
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
    expect(find.text('Play'), findsOneWidget);
    await t.tap(find.text('Play'));
    // Never hop: three bumps end the run.
    for (var i = 0; i < 400 && find.text('Play again').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Play again'), findsOneWidget);
    expect(find.text('hearts'), findsOneWidget);
    expect(find.textContaining('game over', findRichText: true), findsNothing);
    await t.pumpAndSettle();
    expect((v.prefs['hopBest'] as num?) ?? 0, greaterThan(0));
    expect(v.prefs['hopPace'], 'lively');
    // The first postcard is earned at the end of the first run.
    expect(v.prefs['hopCards'], contains('first'));
    expect(find.text('Hello, brave heart'), findsOneWidget);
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

  testWidgets('postcards: the gallery shows earned cards and how to earn the rest', (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final v = FakeVault(logs: [DailyLog(date: '2020-01-01')]);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: AppScope(logs: v.store, settings: const {'hopCards': ['first', 'cloud']}, vault: v, refresh: () async {}, lock: () {}, child: const BuddyHopPage(seed: 1)),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Postcards 2/20'));
    await t.pumpAndSettle();
    expect(find.text('Hello, brave heart'), findsOneWidget);
    expect(find.text('Head in the clouds'), findsOneWidget);
    expect(find.text('Catch 10 hearts in one run'), findsOneWidget);
    await t.tap(find.text('Head in the clouds'));
    await t.pumpAndSettle();
    expect(find.textContaining('soft moments'), findsOneWidget);
  });

  testWidgets('a long autopilot run reaches clouds, bees and power-ups and earns postcards mid-run', (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final v = FakeVault(logs: [DailyLog(date: '2020-01-01')]);
    await t.pumpWidget(StatefulBuilder(
      builder: (c, set) => MaterialApp(
        theme: buildTheme(Brightness.light),
        home: AppScope(logs: v.store, settings: Map.of(v.prefs), vault: v, refresh: () async => set(() {}), lock: () {}, child: const BuddyHopPage(seed: 4, autopilot: true)),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Play'));
    var sawToast = false, sawBanner = false;
    for (var i = 0; i < 60 * 45 && find.text('Play again').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 16));
      sawToast |= find.text('NEW POSTCARD').evaluate().isNotEmpty;
      sawBanner |= find.text('100 POINTS').evaluate().isNotEmpty;
    }
    expect(t.takeException(), isNull);
    expect(sawBanner, isTrue);
    expect(sawToast, isTrue);
    final cards = (v.prefs['hopCards'] as List).cast<String>();
    expect(cards, containsAll(['cloud', 'score100']));
  });

  testWidgets('postcards are never earned twice, even when settings read back stale (emulator bug: 135 copies)', (t) async {
    t.view.physicalSize = const Size(915, 412);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final v = FakeVault(logs: [DailyLog(date: '2020-01-01')]);
    var tick = 0;
    late StateSetter rebuild;
    await t.pumpWidget(StatefulBuilder(
      builder: (c, set) {
        rebuild = set;
        // A new, always-empty settings map on every rebuild: the scope
        // changes (so dependencies change) but never shows what was saved.
        return MaterialApp(
          theme: buildTheme(Brightness.light),
          home: AppScope(logs: v.store, settings: {'tick': tick}, vault: v, refresh: () async {}, lock: () {}, child: const BuddyHopPage(seed: 4, autopilot: true, autopilotFor: 40)),
        );
      },
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Play'));
    for (var i = 0; i < 30 * 42 && find.text('Play again').evaluate().isEmpty; i++) {
      if (i % 10 == 0) rebuild(() => tick++);
      await t.pump(const Duration(milliseconds: 33));
    }
    // Let the run end.
    for (var i = 0; i < 2000 && find.text('Play again').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
    final saved = (v.prefs['hopCards'] as List).cast<String>();
    expect(saved.toSet().length, saved.length);
    for (final p in postcards) {
      expect(find.text(p.title).evaluate().length, lessThanOrEqualTo(1), reason: p.title);
    }
    final header = find.textContaining('new postcard').evaluate().single.widget as Text;
    final n = int.tryParse(header.data!.split(' ').first) ?? 1;
    expect(n, lessThanOrEqualTo(saved.length));
  });

  testWidgets('the game turns sideways and hides the bars, and puts both back on the way out', (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final v = FakeVault(logs: Fixtures.many());
    await t.pumpWidget(shell(v));
    await t.pumpAndSettle();
    await t.tap(find.byType(BuddyPeek));
    await t.pumpAndSettle();
    final orient = calls.where((c) => c.method == 'SystemChrome.setPreferredOrientations').toList();
    expect(orient.first.arguments, ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight']);
    expect(calls.any((c) => c.method == 'SystemChrome.setEnabledSystemUIMode' && c.arguments == 'SystemUiMode.immersiveSticky'), isTrue);
    await t.tap(find.byTooltip('Back to Today'));
    await t.pumpAndSettle();
    final after = calls.where((c) => c.method == 'SystemChrome.setPreferredOrientations').toList();
    expect(after.last.arguments, isEmpty);
    expect(calls.any((c) => c.method == 'SystemChrome.setEnabledSystemUIOverlays'), isTrue);
  });

  for (final b in Brightness.values) {
    for (final (scale, size) in [(1.0, const Size(360, 640)), (2.0, const Size(360, 640)), (1.0, const Size(800, 360)), (2.0, const Size(800, 360))]) {
      testWidgets('accessibility: game start controls and end sheet, ${b.name} ${scale}x at ${size.width.toInt()}x${size.height.toInt()}', (t) async {
        t.view.physicalSize = size;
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
        // The end of a run: the sheet that slides up from the ground.
        await t.tap(find.text('Play'));
        for (var i = 0; i < 400 && find.text('Play again').evaluate().isEmpty; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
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
