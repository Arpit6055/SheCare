// Full-length captures (412 x 2000) of Today and Settings, for review only.
@Tags(['golden'])
library;

import 'dart:io';

import 'package:avela/care.dart';
import 'package:avela/main.dart';
import 'package:avela/ui/scope.dart';
import 'package:avela/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  setUpAll(() async {
    await loadFonts();
    CareLibrary.messages = parseCareMessages(File('assets/care/care-messages.json').readAsStringSync());
  });
  setUp(mockChannels);
  for (final b in Brightness.values) {
    for (final (name, logs) in [
      ('on_period', Fixtures.onPeriod()),
      ('has_it_ended', [start(64), end(60), start(35), end(31), start(6)]),
      ('many', Fixtures.many()),
      ('forgotten_end', [start(64), end(60), start(35), end(31), start(15)]),
    ]) {
      shot('tall $name ${b.name}', (t) async {
        t.view.physicalSize = const Size(412, 2000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final v = FakeVault(logs: logs);
        await t.pumpWidget(MaterialApp(
          theme: withDeviceFonts(buildTheme(b)),
          home: AppScope(logs: v.store, settings: const {}, vault: v, refresh: () async {}, lock: () {}, child: Shell(hasPin: false, onBiometric: (_) async {})),
        ));
        await t.pumpAndSettle();
        await decodeImages(t);
        await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/tall/${name}_${b.name}.png'));
        if (name == 'many') {
          await t.tap(find.byTooltip('Settings'));
          await t.pumpAndSettle();
          await t.drag(find.descendant(of: find.byType(SettingsPage), matching: find.byType(Scrollable)).first, const Offset(0, -700));
          await t.pumpAndSettle();
          await decodeImages(t);
          await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('out/tall/settings_${b.name}.png'));
        }
      });
    }
  }
}
