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
  double x;
  final double y;
  bool taken = false;
  Heart(this.x, this.y);
}

class HopPhysics {
  static const gravity = 34.0;
  static const jumpVelocity = 10.2;

  /// Gravity while the jump is held and the buddy is still rising.
  static const holdGravity = gravity * .42;
  static const maxHold = .26;
  static const buffer = .12;
  static const radius = .5;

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

  final obstacles = <Obstacle>[];
  final hearts = <Heart>[];
  double _nextAt;

  /// Called on events so the screen can add haptics.
  void Function(String event)? onEvent;

  HopWorld({this.pace = Pace.gentle, int? seed}) : _rng = math.Random(seed), speed = pace.start, _nextAt = 9;

  bool get onGround => y <= 0 && vy <= 0;
  int get score => (distance / 2).floor() + heartsTaken * 5;

  /// The smallest gap (between one obstacle's far edge and the next one's
  /// near edge) that is always clearable at [speed]: a full small hop, the
  /// buddy's width, and time to react after landing.
  static double minGap(double speed) => speed * (HopPhysics.airtime() + reaction) + 1.0;

  void press() {
    if (over) return;
    holding = true;
    if (onGround) {
      _jump();
    } else {
      _buffered = HopPhysics.buffer;
    }
  }

  void release() => holding = false;

  void _jump() {
    vy = HopPhysics.jumpVelocity;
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

    // Vertical motion.
    if (!onGround || vy > 0) {
      final rising = vy > 0;
      final g = holding && rising && _holdTime < HopPhysics.maxHold ? HopPhysics.holdGravity : HopPhysics.gravity;
      if (holding && rising) _holdTime += dt;
      vy -= g * dt;
      y += vy * dt;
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
    _nextAt -= dx;
    obstacles.removeWhere((o) => o.x + o.width < -2);
    hearts.removeWhere((h) => h.x < -2 || h.taken);
    while (_nextAt < lookahead) {
      _spawn();
    }

    // Collisions.
    final cy = y + HopPhysics.radius;
    for (final o in obstacles) {
      if (overlaps(y, o.x - buddyX, o.kind) && protectedFor <= 0) {
        lives--;
        protectedFor = protectTime;
        onEvent?.call('bump');
        if (lives <= 0) {
          over = true;
          onEvent?.call('over');
        }
      }
      if (!o.passed && o.x + o.width < buddyX - HopPhysics.radius) {
        o.passed = true;
      }
    }
    for (final h in hearts) {
      final d = math.sqrt(math.pow(h.x - buddyX, 2) + math.pow(h.y - cy, 2));
      if (!h.taken && d < .75) {
        h.taken = true;
        heartsTaken++;
        onEvent?.call('heart');
      }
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

  /// Places the next obstacle at [_nextAt] and moves [_nextAt] past it by a
  /// gap that is always clearable at the speed the buddy will have by then.
  void _spawn() {
    final kinds = ObstacleKind.values;
    final kind = kinds[_rng.nextInt(kinds.length)];
    final o = Obstacle(kind, _nextAt);
    obstacles.add(o);
    // A heart over some obstacles rewards a big hop; some sit in the gaps.
    final roll = _rng.nextDouble();
    if (roll < .35) {
      hearts.add(Heart(o.x + o.width / 2, kind.height + 1.7));
    } else if (roll < .55) {
      hearts.add(Heart(o.x + o.width + 2.5, .6));
    }
    // Speed when the buddy reaches this obstacle is at most pace.max; use the
    // speed then, never less than now.
    final arrive = math.min(pace.max, speed + pace.ramp * (_nextAt / math.max(speed, 1) + 1));
    final gap = minGap(arrive) * (1 + _rng.nextDouble() * .9);
    _nextAt += kind.width + gap;
  }
}
