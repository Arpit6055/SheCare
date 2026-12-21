// Captures at a real phone density (412x915 dp at 3x, 1236x2745 px), so the
// sharpness of the 3D illustrations can be judged as a phone shows them.
// The main matrix renders at 1x, where every source is big enough.
//
//   GOLDEN_PHASE=glass flutter test test_goldens/dpr3_scenes_test.dart --update-goldens
@Tags(['golden'])
library;

import 'package:avela/main.dart';
import 'package:avela/ui/onboarding.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';

import 'glass_scenes_test.dart' show app, lock, shell;
import 'support.dart';

void main() {
  setUpAll(loadFonts);
  setUp(mockChannels);

  for (final b in Brightness.values) {
    final v = Viewport('412x915_${b.name}_dpr3', const Size(412, 915), b, 1);
    Future<void> setup(WidgetTester t) async {
      t.view.physicalSize = const Size(412 * 3, 915 * 3);
      t.view.devicePixelRatio = 3;
      t.platformDispatcher.platformBrightnessTestValue = b;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
    }

    shot('dpr3 $b', (t) async {
      await setup(t);
      await t.pumpWidget(app(Onboarding(onDone: (_) async {}, onRecover: () {})));
      await shoot(t, 'dpr3_welcome', v);
      await t.pumpWidget(shell(Fixtures.many()));
      await shoot(t, 'dpr3_today_many', v);
      await t.pumpWidget(shell(Fixtures.onPeriod()));
      await shoot(t, 'dpr3_today_on_period', v);
      await t.pumpWidget(lock());
      await shoot(t, 'dpr3_lock', v);
      await t.pumpWidget(const SizedBox());
    });
  }
}
