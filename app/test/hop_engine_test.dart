// Buddy Hop: physics, feel and, above all, fairness. A player must always
// have a human-sized timing window to clear every obstacle at every speed,
// and obstacles must never come so close that one forces a bump.

import 'package:avela/game/hop_engine.dart';
import 'package:avela/game/hop_postcards.dart';
import 'package:flutter_test/flutter_test.dart';

/// Seconds of timing window to clear [kind] at [speed] when the jump is held
/// for [hold] seconds: presses at every distance ahead are simulated.
double window(ObstacleKind kind, double speed, double hold) {
  const dt = HopWorld.step;
  var clear = 0;
  const stepD = .01;
  for (var d = 0.0; d < 10; d += stepD) {
    var y = 0.0, vy = HopPhysics.jumpVelocity, t = 0.0, dx = d;
    var hit = false;
    while (true) {
      final g = t < hold && vy > 0 ? HopPhysics.holdGravity : HopPhysics.gravity;
      vy -= g * dt;
      y += vy * dt;
      t += dt;
      dx -= speed * dt;
      if (y <= 0) y = 0;
      if (HopWorld.overlaps(y, dx, kind)) {
        hit = true;
        break;
      }
      if (y == 0) {
        // Landed: check it is past the obstacle, not in front of it or on it.
        if (dx + kind.width > -HopPhysics.radius && dx < HopPhysics.radius) hit = true;
        if (dx > 0) hit = true; // landed before reaching it
        break;
      }
    }
    if (!hit) clear++;
  }
  return clear * stepD / speed;
}

void main() {
  test('a tap is a small hop and a hold a big one', () {
    final small = HopPhysics.apex(), big = HopPhysics.apex(hold: HopPhysics.maxHold);
    expect(small, closeTo(1.53, .05));
    expect(big, greaterThan(small * 1.4));
    expect(HopPhysics.airtime(), inInclusiveRange(.55, .7));
  });

  test('every obstacle has at least a 100 ms window at every speed, with a tap and with a hold', () {
    var minBest = 99.0;
    for (final pace in Pace.values) {
      for (var v = pace.start; v <= pace.max + 1e-9; v += .5) {
        for (final k in ObstacleKind.values) {
          final tap = window(k, v, 0), hold = window(k, v, HopPhysics.maxHold);
          final best = tap > hold ? tap : hold;
          minBest = best < minBest ? best : minBest;
          expect(best, greaterThanOrEqualTo(.1), reason: '${k.name} at $v u/s: tap ${tap.toStringAsFixed(3)}s, hold ${hold.toStringAsFixed(3)}s');
        }
      }
    }
    // ignore: avoid_print
    print('smallest timing window: ${(minBest * 1000).round()} ms');
  });

  test('gaps always leave room to land, react and hop again (10,000 obstacles, both paces)', () {
    for (final pace in Pace.values) {
      final w = HopWorld(pace: pace, seed: 7);
      final seen = <Obstacle>{};
      Obstacle? last;
      var checked = 0;
      while (checked < 10000) {
        w.advance(.25);
        w.lives = 99; // keep running; this test is about the layout
        w.over = false;
        final fresh = w.obstacles.where((o) => !seen.contains(o)).toList()..sort((a, b) => a.x.compareTo(b.x));
        for (final o in fresh) {
          seen.add(o);
          if (last != null) {
            // Checked when the pair first appears; the generator plans for
            // the higher speed the buddy will have on arrival.
            final gap = o.x - (last.x + last.width);
            expect(gap, greaterThanOrEqualTo(HopWorld.minGap(w.speed) - 1e-6), reason: 'gap $gap at ${w.speed}');
            checked++;
          }
          last = o;
        }
      }
    }
  });

  test('a simple timed player clears 2,000 obstacles without a bump', () {
    for (final pace in Pace.values) {
      final w = HopWorld(pace: pace, seed: 3);
      var bumps = 0;
      w.onEvent = (e) {
        if (e == 'bump') bumps++;
      };
      var cleared = 0;
      Obstacle? target;
      var holdLeft = 0.0;
      while (cleared < 2000 && !w.over) {
        final next = w.obstacles.where((o) => o.x + o.width > HopWorld.buddyX - .5).fold<Obstacle?>(null, (a, o) => a == null || o.x < a.x ? o : a);
        if (next != null && w.onGround && !identical(next, target)) {
          // Press when the obstacle is at a distance inside its window: aim
          // to be at the top of the hop above the obstacle's middle.
          final hold = next.kind == ObstacleKind.bush ? HopPhysics.maxHold : 0.0;
          final up = HopPhysics.airtime(hold: hold) / 2;
          final lead = w.speed * up - next.width / 2;
          if (next.x - HopWorld.buddyX <= lead) {
            w.press();
            holdLeft = hold;
            target = next;
            cleared++;
          }
        }
        w.advance(HopWorld.step);
        if (holdLeft > 0) {
          holdLeft -= HopWorld.step;
          if (holdLeft <= 0) w.release();
        } else {
          w.release();
        }
      }
      expect(bumps, 0, reason: pace.name);
      expect(cleared, 2000);
    }
  });

  test('bumps cost a life, then a moment of protection; three bumps end the run', () {
    final w = HopWorld(seed: 1);
    final events = <String>[];
    w.onEvent = events.add;
    while (!w.over && w.time < 120) {
      w.advance(.1); // never jumps
    }
    expect(w.over, isTrue);
    expect(events.where((e) => e == 'bump').length, HopWorld.startLives);
    expect(events.last, 'over');
  });

  test('a press just before landing still jumps (buffering)', () {
    final w = HopWorld(seed: 2);
    w.press();
    w.release();
    while (w.vy > -6) {
      w.advance(HopWorld.step);
    }
    // About to land: press now.
    w.press();
    var jumped = false;
    w.onEvent = (e) {
      if (e == 'jump') jumped = true;
    };
    w.advance(.15);
    expect(jumped, isTrue);
  });

  test('same seed and input give the same run (fixed step)', () {
    int run() {
      final w = HopWorld(seed: 9);
      for (var i = 0; i < 600; i++) {
        if (i % 50 == 0) w.press();
        if (i % 50 == 10) w.release();
        w.advance(1 / 60);
      }
      return w.score * 1000 + w.lives;
    }

    expect(run(), run());
  });

  test('gentle pace is slower and stays slower', () {
    expect(Pace.gentle.start, lessThan(Pace.lively.start));
    expect(Pace.gentle.max, lessThan(Pace.lively.max));
  });

  test('clouds: out of reach of a tap, reached with a held hop, landed on from above only', () {
    expect(HopPhysics.apex(), lessThan(HopPhysics.cloudTop - .3));
    expect(HopPhysics.apex(hold: HopPhysics.maxHold), greaterThan(HopPhysics.cloudTop + .5));
    final w = HopWorld(seed: 1);
    w.obstacles.clear();
    final cloud = Platform(HopWorld.buddyX + 1.2, 4, HopPhysics.cloudTop);
    w.platforms.add(cloud);
    final events = <String>[];
    w.onEvent = events.add;
    w.press(); // held hop
    w.advance(HopPhysics.maxHold);
    w.release();
    w.advance(.6);
    expect(w.standingOn, same(cloud));
    expect(w.y, HopPhysics.cloudTop);
    expect(events, contains('cloud'));
    // Walks off the end and falls back to the ground.
    w.advance(1.5);
    expect(w.standingOn, isNull);
    expect(w.y, 0);
  });

  test('bees: walking under them is always safe, hopping into one is a bump', () {
    final w = HopWorld(seed: 1);
    w.obstacles.clear();
    for (var i = 0; i < 40; i++) {
      w.bees.add(Bee(HopWorld.buddyX + 3 + i * 2.0, 2.15, i * .7));
    }
    var bumps = 0;
    w.onEvent = (e) => e == 'bump' ? bumps++ : null;
    // Lowest point of any bee, against the top of the buddy's hitbox.
    expect(2.15 - .22 - Bee.radius, greaterThan(1 + .1));
    for (var i = 0; i < 2000; i++) {
      w.obstacles.clear();
      w.advance(HopWorld.step);
    }
    expect(bumps, 0);
    final w2 = HopWorld(seed: 1);
    w2.obstacles.clear();
    w2.bees.add(Bee(HopWorld.buddyX + 1.5, 2.15, 0));
    var hit = false;
    w2.onEvent = (e) => e == 'bump' ? hit = true : null;
    w2.press();
    for (var i = 0; i < 120; i++) {
      w2.obstacles.clear();
      w2.advance(HopWorld.step);
    }
    expect(hit, isTrue);
  });

  test('wings: taps flap, the buddy stays up, under a ceiling, for a few seconds', () {
    final w = HopWorld(seed: 1);
    w.powers.add(PowerUp(HopWorld.buddyX + .5, .6, PowerKind.wings));
    w.advance(.2);
    expect(w.flying, isTrue);
    var top = 0.0;
    for (var i = 0; i < 60; i++) {
      w.obstacles.clear();
      w.bees.clear();
      if (i % 3 == 0) w.press();
      w.advance(.1);
      w.release();
      top = top > w.y ? top : w.y;
    }
    expect(w.flaps, greaterThan(10));
    expect(top, lessThanOrEqualTo(HopPhysics.ceiling));
    expect(top, greaterThan(HopPhysics.cloudTop));
    w.advance(2);
    expect(w.flying, isFalse);
  });

  test('a bubble shield takes one bump instead of a life', () {
    final w = HopWorld(seed: 1);
    w.shield = true;
    final events = <String>[];
    w.onEvent = events.add;
    while (w.bumps == 0 && w.time < 60) {
      w.advance(.05);
    }
    expect(events.where((e) => e == 'shield' || e == 'bump').first, 'shield');
    expect(w.shieldSaves, 1);
    expect(w.lives, HopWorld.startLives - 1);
  });

  test('a long run has clouds, bees and power-ups, each with clear ground around it', () {
    for (final pace in Pace.values) {
      final w = HopWorld(pace: pace, seed: 11);
      final seenP = <Platform>{}, seenB = <Bee>{}, seenU = <PowerUp>{};
      while (w.time < 600) {
        w.advance(.25);
        w.lives = 99;
        w.over = false;
        final things = [
          for (final p in w.platforms.where((p) => seenP.add(p))) (p.x, p.x + p.width),
          for (final b in w.bees.where((b) => seenB.add(b))) (b.x - Bee.radius, b.x + Bee.radius),
          for (final u in w.powers.where((u) => seenU.add(u))) (u.x - .4, u.x + .4),
        ];
        for (final (a, b) in things) {
          for (final o in w.obstacles) {
            final gap = o.x > b ? o.x - b : a - (o.x + o.width);
            expect(gap, greaterThanOrEqualTo(HopWorld.minGap(w.speed)), reason: 'gap $gap at ${w.speed}');
          }
        }
      }
      expect(seenP.length, greaterThan(10), reason: pace.name);
      expect(seenB.length, greaterThan(10), reason: pace.name);
      expect(seenU.length, greaterThan(5), reason: pace.name);
    }
  });

  test('postcards: 20 with unique ids and pictures; owned ones never come back; the crown needs all the others', () {
    expect(postcards.length, 20);
    expect(postcards.map((p) => p.id).toSet().length, 20);
    expect(postcards.map((p) => p.asset).toSet().length, 20);
    expect(postcards.where((p) => p.art != null).length, 11);
    final w = HopWorld(seed: 1)
      ..heartsTaken = 30
      ..cloudLandings = 6
      ..beesPassed = 20
      ..flaps = 40
      ..shieldSaves = 1
      ..bumps = 2
      ..distance = 3000;
    w.powersTaken.addAll(PowerKind.values);
    final all = newlyEarned(w, const PostcardContext(onPeriod: true, runOver: true), {});
    expect(all.length, 20, reason: all.map((p) => p.id).join(','));
    final owned = {for (final p in all) p.id};
    expect(newlyEarned(w, const PostcardContext(onPeriod: true, runOver: true), owned), isEmpty);
    // 18 of the other 19 owned, and a fresh run earns nothing new: no crown.
    final eighteen = {for (final p in postcards.where((p) => p.id != 'crown' && p.id != 'trophy')) p.id};
    expect(newlyEarned(HopWorld(seed: 1), const PostcardContext(), eighteen), isEmpty);
    // The 19th arrives in the same check: the crown comes with it.
    expect(newlyEarned(w, const PostcardContext(), eighteen).map((p) => p.id), ['trophy', 'crown']);
  });
}
