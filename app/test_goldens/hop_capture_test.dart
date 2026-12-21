// Captures of Buddy Hop and the breathing minute (review only).
//   flutter test test_goldens/hop_capture_test.dart --update-goldens
@Tags(['golden'])
library;

import 'package:avela/game/breathe_page.dart';
import 'package:avela/game/buddy_hop_page.dart';
import 'package:avela/ui/illustration.dart';
import 'package:avela/ui/scope.dart';
import 'package:avela/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);
  setUp(mockChannels);
  for (final size in [const Size(800, 360), const Size(915, 412), const Size(412, 915)]) {
    for (final b in Brightness.values) {
      final tag = '${size.width.toInt()}x${size.height.toInt()}_${b.name}';
      shot('hop $tag', (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final v = FakeVault(logs: Fixtures.many(), settings: {'buddy': 'bunny'});
        Widget app(Widget home) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: withDeviceFonts(buildTheme(b)),
          home: AppScope(logs: v.store, settings: v.prefs, vault: v, refresh: () async {}, lock: () {}, child: home),
        );
        await t.pumpWidget(app(const BuddyHopPage(seed: 4)));
        await t.pumpAndSettle();
        await decodeImages(t);
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await t.pump();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/hop/1_ready_$tag.png'));
        await t.tap(find.text('Play'));
        for (var i = 0; i < 30; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
        final g = await t.startGesture(Offset(size.width / 2, size.height / 2));
        for (var i = 0; i < 14; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/hop/2_playing_$tag.png'));
        await g.up();
        for (var i = 0; i < 400 && find.text('Play again').evaluate().isEmpty; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        await t.pumpAndSettle();
        await t.runAsync(() async {
          for (final el in find.byType(Image).evaluate()) {
            await precacheImage((el.widget as Image).image, el);
          }
        });
        await t.pump();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/hop/3_end_$tag.png'));
        // Later in a run: clouds, bees, power-ups and the sky turning.
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(app(const BuddyHopPage(seed: 4, autopilot: true)));
        await t.pumpAndSettle();
        await decodeImages(t);
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await t.pump();
        await t.tap(find.text('Play'));
        var n = 0;
        for (var i = 0; i < 60 * 75 && find.text('Play again').evaluate().isEmpty; i++) {
          await t.pump(const Duration(milliseconds: 16));
          if (i == 60 * 14 || i == 60 * 30 || i == 60 * 48 || i == 60 * 70) {
            await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/hop/5_run${n++}_$tag.png'));
          }
        }
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(app(const BuddyHopPage(seed: 4)));
        await t.pumpAndSettle();
        await t.tap(find.textContaining('Postcards'));
        await t.pumpAndSettle();
        await t.runAsync(() async {
          for (final el in find.byType(Image).evaluate()) {
            await precacheImage((el.widget as Image).image, el);
          }
        });
        await t.pump();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/hop/6_postcards_$tag.png'));
        await t.scrollUntilVisible(
          find.text('Collect every other postcard'),
          300,
          scrollable: find.descendant(of: find.byType(CustomScrollView).last, matching: find.byType(Scrollable)).first,
        );
        await t.pumpAndSettle();
        await t.runAsync(() async {
          for (final el in find.byType(Image).evaluate()) {
            await precacheImage((el.widget as Image).image, el);
          }
        });
        await t.pump();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/hop/7_stickers_$tag.png'));
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(app(const BreathePage(buddy: Buddy.bunny)));
        await t.runAsync(() async {
          for (final el in find.byType(Image).evaluate()) {
            await precacheImage((el.widget as Image).image, el);
          }
        });
        await t.pump(const Duration(milliseconds: 3800));
        await t.pump();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/hop/4_breathe_$tag.png'));
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
