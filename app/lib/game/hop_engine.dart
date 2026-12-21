// Buddy Hop: the rules of the little runner game, with no Flutter in it, so
// every number that decides whether the game is fair can be tested.
//
// World units: the buddy is 1 unit across; the ground is y = 0 and y grows
// upwards. The world scrolls left at [HopWorld.speed] units per second.
//
// Feel (standard platformer techniques):
// * Variable jump: holding keeps gravity light while rising, so a tap is a
//   small hop and a hold is a big one.
// * Jump buffering: a press shortly before landing still jumps on landing.
// * Forgiving hitboxes: the buddy's circle is shrunk, obstacles are inset.
// * Fixed time step: the same input gives the same result on any phone.
//
// Fairness: obstacles are never closer than a full hop plus a reaction time
// at the current speed, so every run can be cleared (tested over 10,000
// obstacles at every speed).
//
// Things in the air: cloud platforms to land on (one-way, reached with a
// held hop), hearts in arcs and rows, bees that buzz overhead (walk under
// them, do not hop into them), and three power-ups: wings (tap to flap for a
// few seconds), a bubble shield (absorbs one bump) and a heart magnet. All of
// them sit in their own clear stretch of ground, so they never make a ground
// obstacle harder.
//
// Cosy by design: three lives, a moment of protection after a bump, a
// gentle pace option, and the run ends with a smile, not a "game over".

import 'dart:math' as math;

enum Pace {
  gentle(5.0, 8.5, .08),
  lively(6.5, 12.0, .14);

  /// Units per second at the start and at most, and the increase per second.
  final double start, max, ramp;
  const Pace(this.start, this.max, this.ramp);
}

enum ObstacleKind {
  pebbles(.75, .5),
  bush(.95, 1.05),
  puddle(1.5, .12);

  final double width, height;
  const ObstacleKind(this.width, this.height);
}

class Obstacle {
  final ObstacleKind kind;
  double x;
  bool passed = false;
  Obstacle(this.kind, this.x);
  double get width => kind.width;
  double get height => kind.height;
}

class Heart {
  double x, y;
  bool taken = false;
  Heart(this.x, this.y);
}

/// A cloud to land on. One-way: you pass up through it and land on top.
class Platform {
  double x;
  final double width, top;
  bool visited = false;
  Platform(this.x, this.width, this.top);
}

/// A bee buzzing overhead on a gentle wave.
class Bee {
  static const radius = .32;
  double x;
  final double baseY, phase;
  bool passed = false;
  Bee(this.x, this.baseY, this.phase);
  double yAt(double time) => baseY + .22 * math.sin(time * 3.2 + phase);
}

enum PowerKind { wings, shield, magnet }

class PowerUp {
  double x;
  final double y;
  final PowerKind kind;
  bool taken = false;
  PowerUp(this.x, this.y, this.kind);
}

class HopPhysics {
  static const gravity = 34.0;
  static const jumpVelocity = 10.2;

  /// Gravity while the jump is held and the buddy is still rising.
  static const holdGravity = gravity * .42;
  static const maxHold = .26;
  static const buffer = .12;
  static const radius = .5;

  /// Wings: lighter gravity, each tap a flap, a ceiling, for [wingTime] s.
  static const flapVelocity = 6.4, wingGravity = gravity * .3, ceiling = 4.0, wingTime = 7.0;
  static const magnetTime = 8.0;

  /// Height of the top of a cloud: above a tap's apex (1.53), well under a
  /// held hop's (about 2.8), so clouds reward holding.
  static const cloudTop = 2.0;

  /// Hitbox shrink for the buddy, and inset for obstacles.
  static const forgive = .78, inset = .1;

  /// Seconds in the air for a jump held for [hold] seconds (simulated with the
  /// same step as the game).
  static double airtime({double hold = 0}) {
    var y = 0.0, vy = jumpVelocity, t = 0.0;
    const dt = HopWorld.step;
    do {
      final g = t < hold && vy > 0 ? holdGravity : gravity;
      vy -= g * dt;
      y += vy * dt;
      t += dt;
    } while (y > 0);
    return t;
  }

  static double apex({double hold = 0}) {
    var y = 0.0, vy = jumpVelocity, t = 0.0, top = 0.0;
    const dt = HopWorld.step;
    do {
      final g = t < hold && vy > 0 ? holdGravity : gravity;
      vy -= g * dt;
      y += vy * dt;
      t += dt;
      top = math.max(top, y);
    } while (y > 0);
    return top;
  }
}

class HopWorld {
  static const step = 1 / 120;

  /// The buddy's fixed horizontal position (its centre), in units from the
  /// left edge of the view.
  static const buddyX = 2.2;

  /// How far ahead obstacles are created.
  static const lookahead = 16.0;
  static const startLives = 3;
  static const protectTime = 1.4;

  /// Seconds a player needs to see an obstacle and react after landing.
  static const reaction = .32;

  final Pace pace;
  final math.Random _rng;

  double speed;
  double distance = 0;
  double time = 0;
  double y = 0, vy = 0;
  bool holding = false;
  double _holdTime = 0, _buffered = -1;
  int lives = startLives;
  int heartsTaken = 0;
  double protectedFor = 0;
  bool over = false;

  /// For drawing: rolling angle and a squash after landing (0..1).
  double roll = 0, squash = 0;

  /// The heart caught most recently, for its pop effect.
  Heart? lastTaken;

  /// Whether the hop in progress is being held (for the hold glow).
  bool get boosting => holding && vy > 0 && _holdTime < HopPhysics.maxHold;

  final obstacles = <Obstacle>[];
  final hearts = <Heart>[];
  final platforms = <Platform>[];
  final bees = <Bee>[];
  final powers = <PowerUp>[];
  double _nextAt;

  /// The cloud being stood on, if any.
  Platform? standingOn;
  double wingTime = 0, magnetTime = 0;
  bool shield = false;

  /// Run statistics (for postcards and the end screen).
  int cloudLandings = 0, beesPassed = 0, shieldSaves = 0, bumps = 0, flaps = 0;
  final powersTaken = <PowerKind>{};
  double _cleanFrom = 0;

  /// Points scored since the last bump.
  int get cleanPoints => ((distance - _cleanFrom) / 2).floor();
  bool get flying => wingTime > 0;
  double _lastPower = 0;

  /// Called on events so the screen can add haptics.
  void Function(String event)? onEvent;

  HopWorld({this.pace = Pace.gentle, int? seed}) : _rng = math.Random(seed), speed = pace.start, _nextAt = 9;

  double get support => standingOn?.top ?? 0;
  bool get onGround => y <= support && vy <= 0;
  int get score => (distance / 2).floor() + heartsTaken * 5;

  /// The smallest gap (between one obstacle's far edge and the next one's
  /// near edge) that is always clearable at [speed]: a full small hop, the
  /// buddy's width, and time to react after landing.
  static double minGap(double speed) => speed * (HopPhysics.airtime() + reaction) + 1.0;

  /// The clear ground kept on both sides of anything in the air (clouds,
  /// bees, power-ups): a full held hop plus a reaction, plus room for the
  /// bee's or cloud's own size, so hopping an obstacle never carries the
  /// buddy into a bee.
  static double clearGap(double speed) => speed * (HopPhysics.airtime(hold: HopPhysics.maxHold) + reaction) + 2.0;

  void press() {
    if (over) return;
    holding = true;
    if (flying) {
      vy = HopPhysics.flapVelocity;
      standingOn = null;
      flaps++;
      onEvent?.call('flap');
    } else if (onGround) {
      _jump();
    } else {
      _buffered = HopPhysics.buffer;
    }
  }

  void release() => holding = false;

  void _jump() {
    vy = HopPhysics.jumpVelocity;
    standingOn = null;
    _holdTime = 0;
    _buffered = -1;
    onEvent?.call('jump');
  }

  /// Advances by [dt] seconds in fixed steps; returns the steps taken.
  int advance(double dt) {
    var n = 0;
    for (var left = dt; left > 1e-9 && !over; left -= step) {
      _tick(step);
      n++;
    }
    return n;
  }

  void _tick(double dt) {
    time += dt;
    speed = math.min(pace.max, pace.start + pace.ramp * time);
    final dx = speed * dt;
    distance += dx;
    roll += dx / HopPhysics.radius;
    squash = math.max(0, squash - dt * 6);
    if (protectedFor > 0) protectedFor -= dt;
    if (_buffered > 0) _buffered -= dt;

    if (wingTime > 0) {
      wingTime -= dt;
      if (wingTime <= 0) onEvent?.call('wingsEnd');
    }
    if (magnetTime > 0) magnetTime -= dt;

    // Walking off the end of a cloud.
    final on = standingOn;
    if (on != null && (on.x + on.width < buddyX - HopPhysics.radius * .5 || on.x > buddyX + HopPhysics.radius * .5)) standingOn = null;

    // Vertical motion.
    if (y > support || vy > 0) {
      final rising = vy > 0;
      double g;
      if (flying) {
        g = HopPhysics.wingGravity;
      } else {
        g = holding && rising && _holdTime < HopPhysics.maxHold ? HopPhysics.holdGravity : HopPhysics.gravity;
      }
      if (holding && rising) _holdTime += dt;
      vy -= g * dt;
      if (flying) vy = math.max(vy, -3.2);
      final before = y;
      y += vy * dt;
      if (y > HopPhysics.ceiling) {
        y = HopPhysics.ceiling;
        vy = math.min(vy, 0);
      }
      // Landing on a cloud (from above only).
      if (vy <= 0) {
        for (final p in platforms) {
          if (before >= p.top - 1e-9 && y <= p.top && p.x - .3 <= buddyX && buddyX <= p.x + p.width + .3) {
            y = p.top;
            vy = 0;
            standingOn = p;
            squash = 1;
            onEvent?.call('land');
            if (!p.visited) {
              p.visited = true;
              cloudLandings++;
              onEvent?.call('cloud');
            }
            if (_buffered > 0) _jump();
            break;
          }
        }
      }
      if (y <= 0) {
        y = 0;
        vy = 0;
        squash = 1;
        onEvent?.call('land');
        if (_buffered > 0) _jump();
      }
    }

    // Scroll and spawn.
    for (final o in obstacles) {
      o.x -= dx;
    }
    for (final h in hearts) {
      h.x -= dx;
    }
    for (final p in platforms) {
      p.x -= dx;
    }
    for (final b in bees) {
      b.x -= dx;
    }
    for (final p in powers) {
      p.x -= dx;
    }
    _nextAt -= dx;
    obstacles.removeWhere((o) => o.x + o.width < -2);
    hearts.removeWhere((h) => h.x < -2 || h.taken);
    platforms.removeWhere((p) => p.x + p.width < -2);
    bees.removeWhere((b) => b.x < -2);
    powers.removeWhere((p) => p.x < -2 || p.taken);
    while (_nextAt < lookahead) {
      _spawn();
    }

    // Collisions.
    final cy = y + HopPhysics.radius;
    var hit = false;
    for (final o in obstacles) {
      if (overlaps(y, o.x - buddyX, o.kind)) hit = true;
      if (!o.passed && o.x + o.width < buddyX - HopPhysics.radius) {
        o.passed = true;
      }
    }
    for (final b in bees) {
      final dxB = b.x - buddyX, dyB = b.yAt(time) - cy;
      final reach = HopPhysics.radius * HopPhysics.forgive + Bee.radius;
      if (dxB * dxB + dyB * dyB < reach * reach) hit = true;
      if (!b.passed && b.x < buddyX - 1) {
        b.passed = true;
        beesPassed++;
        onEvent?.call('bee');
      }
    }
    if (hit && protectedFor <= 0) _bump();
    if (over) return;
    for (final h in hearts) {
      if (magnetTime > 0 && !h.taken) {
        final ddx = buddyX - h.x;
        if (ddx > -6 && ddx < 1) {
          // Drift towards the buddy.
          h.x += ddx * math.min(1, dt * 6);
          h.y += (cy - h.y) * math.min(1, dt * 6);
        }
      }
      final d = math.sqrt(math.pow(h.x - buddyX, 2) + math.pow(h.y - cy, 2));
      if (!h.taken && d < .75) {
        h.taken = true;
        lastTaken = h;
        heartsTaken++;
        onEvent?.call('heart');
      }
    }
    for (final p in powers) {
      final d = math.sqrt(math.pow(p.x - buddyX, 2) + math.pow(p.y - cy, 2));
      if (!p.taken && d < .8) {
        p.taken = true;
        powersTaken.add(p.kind);
        switch (p.kind) {
          case PowerKind.wings:
            wingTime = HopPhysics.wingTime;
          case PowerKind.shield:
            shield = true;
          case PowerKind.magnet:
            magnetTime = HopPhysics.magnetTime;
        }
        onEvent?.call('power:${p.kind.name}');
      }
    }
  }

  void _bump() {
    protectedFor = protectTime;
    if (shield) {
      shield = false;
      shieldSaves++;
      onEvent?.call('shield');
      return;
    }
    lives--;
    bumps++;
    _cleanFrom = distance;
    onEvent?.call('bump');
    if (lives <= 0) {
      over = true;
      onEvent?.call('over');
    }
  }

  /// Whether the buddy, with its bottom at height [y], touches an obstacle
  /// of [kind] whose near edge is [dx] units ahead of the buddy's centre.
  static bool overlaps(double y, double dx, ObstacleKind kind) {
    final r = HopPhysics.radius * HopPhysics.forgive;
    final cy = y + HopPhysics.radius;
    final left = dx + HopPhysics.inset, right = dx + kind.width - HopPhysics.inset;
    final top = kind.height - (kind == ObstacleKind.puddle ? 0 : HopPhysics.inset);
    final nx = 0.0.clamp(left, right);
    final ny = cy.clamp(0.0, top);
    return nx * nx + (cy - ny) * (cy - ny) < r * r;
  }

  /// Places the next thing at [_nextAt] and moves [_nextAt] past it. Ground
  /// obstacles are followed by a gap that is always clearable at the speed
  /// the buddy will have by then; things in the air get a [clearGap] of
  /// empty ground on both sides.
  void _spawn() {
    // Speed when the buddy reaches this spot is at most pace.max; use the
    // speed then, never less than now.
    final arrive = math.min(pace.max, speed + pace.ramp * (_nextAt / math.max(speed, 1) + 1));
    final at = time + _nextAt / math.max(speed, 1);
    final pick = _rng.nextDouble();
    final extra = clearGap(arrive) - minGap(arrive);
    if (at > 8 && pick < .1) {
      // A cloud with a row of hearts on top.
      final width = 3.0 + _rng.nextDouble() * 1.4;
      final p = Platform(_nextAt + extra, width, HopPhysics.cloudTop);
      platforms.add(p);
      for (var i = 0; i < 3; i++) {
        hearts.add(Heart(p.x + width * (i + 1) / 4, p.top + .75));
      }
      _nextAt = p.x + width + clearGap(arrive) * (1 + _rng.nextDouble() * .3);
      return;
    }
    if (at > 14 && pick < .2) {
      // A bee overhead: walk under it.
      final b = Bee(_nextAt + extra, 2.15, _rng.nextDouble() * math.pi * 2);
      bees.add(b);
      _nextAt = b.x + clearGap(arrive) * (1 + _rng.nextDouble() * .3);
      return;
    }
    if (at > 18 && at - _lastPower > 22 && pick < .3) {
      _lastPower = at;
      final kind = PowerKind.values[_rng.nextInt(PowerKind.values.length)];
      final p = PowerUp(_nextAt + extra, 1.75, kind);
      powers.add(p);
      _nextAt = p.x + clearGap(arrive) * (1 + _rng.nextDouble() * .3);
      return;
    }
    final kinds = ObstacleKind.values;
    final kind = kinds[_rng.nextInt(kinds.length)];
    final o = Obstacle(kind, _nextAt);
    obstacles.add(o);
    // Hearts: an arc over some obstacles (a held hop collects all three), a
    // single one in some gaps.
    final roll = _rng.nextDouble();
    if (roll < .3) {
      final mid = o.x + o.width / 2;
      final top = kind.height + 1.5;
      hearts
        ..add(Heart(mid - 1.1, top - .45))
        ..add(Heart(mid, top))
        ..add(Heart(mid + 1.1, top - .45));
    } else if (roll < .5) {
      hearts.add(Heart(o.x + o.width + 2.5, .6));
    }
    final gap = minGap(arrive) * (1 + _rng.nextDouble() * .9);
    _nextAt += kind.width + gap;
  }
}
