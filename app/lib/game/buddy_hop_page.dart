// Buddy Hop on screen. The comfort buddy, cut out of the owner's animal art,
// stands on two little feet and runs through a sky that turns from day to
// golden hour, dusk and a starry night as the run goes on.
//
// Everything happens inside the scene: the start controls sit on the
// ground under the buddy, the score floats on top, and the end of a run
// slides up from the ground with the postcards earned. No pop-up boxes
// except Pause.
//
// Game feel: squash and stretch on every hop and landing, trotting feet,
// dust, heart sparks, "+5" pop-ups, a soft shake (never under reduced
// motion) on a bump, confetti and a kind line every 100 points, and short
// tips that appear the first time something new shows up. Controls stay
// one finger anywhere: tap to hop, hold to hop higher, tap to flap with
// wings. No network, no sound files.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../cycle_engine.dart' show Status;
import '../main.dart' show ListenableScope;
import '../ui/illustration.dart';
import '../ui/scope.dart';
import '../ui/tokens.dart';
import 'breathe_page.dart';
import 'hop_engine.dart';
import 'hop_postcards.dart';

const buddyHeroTag = 'buddy-hop-hero';

/// Opens the game from [context] (Today's ring).
Future<void> openBuddyHop(BuildContext context) {
  final scope = AppScope.of(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 560),
      reverseTransitionDuration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 380),
      // A live scope, so the best score and postcards saved during play are
      // read back (a snapshot of the settings would go stale).
      pageBuilder: (_, _, _) => ListenableScope(parent: scope, builder: (_) => const BuddyHopPage()),
      transitionsBuilder: (_, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: child,
      ),
    ),
  );
}

/// The buddy sitting on the rim of Today's centre circle, with a small
/// "Play" tag under its feet: the game's front door. [rise] (0..1) pops it
/// up as the ring draws in.
class BuddyPeek extends StatelessWidget {
  final double size;
  final double rise;
  const BuddyPeek({super.key, this.size = 56, this.rise = 1});

  static double width(double size) => math.max(48, size * 1.3);
  static double height(double size) => size * BuddyFigure.heightRatio + 26;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final buddy = Buddy.from(scope.settings);
    final t = context.tone;
    final k = Curves.easeOutBack.transform(rise.clamp(0.0, 1.0));
    return Semantics(
      container: true,
      button: true,
      label: 'Play Buddy Hop with ${buddy.label}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          openBuddyHop(context);
        },
        child: SizedBox(
          width: width(size),
          height: height(size),
          child: Opacity(
            opacity: rise.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: k,
              alignment: Alignment.bottomCenter,
              child: Column(
                children: [
                  Hero(
                    tag: buddyHeroTag,
                    child: BuddyFigure(buddy, size: size),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: t.ink,
                      borderRadius: BorderRadius.circular(Radii.pill),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 6, offset: const Offset(0, 2))],
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_arrow_rounded, size: 14, color: t.card),
                          const SizedBox(width: 2),
                          Text(
                            'Play',
                            style: TextStyle(color: t.card, fontSize: 11, fontWeight: FontWeight.w700, height: 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Phase { ready, playing, paused, over }

/// Layout of the scene in pixels for a given size.
class _Geo {
  final Size size;
  final double u, ground;

  /// The game turns the phone sideways; portrait is kept for tablets in
  /// split screen and for tests.
  bool get landscape => size.width > size.height;
  // Landscape: the ground at 80% of the height, about 18 units of world
  // across a phone. Portrait: the controls under the ground get at least
  // 236 px, and tall phones keep more sky than grass.
  _Geo(this.size)
    : u = size.width > size.height ? math.min(size.height * .12, size.width / 9) : math.min(size.height * .105, size.width / 7.2),
      ground = size.width > size.height ? size.height * .8 : size.height - math.max(size.height * .27, 236.0);
  double get sidePanel => math.min(380, size.width * .44);
  double get sprite => u * 1.4;
  Offset at(double x, double y) => Offset(x * u, ground - y * u);
}

/// A particle, in world units.
class _P {
  double x, y, vx, vy, life;
  final double max, size;
  final Color color;
  final int kind; // 0 dust, 1 spark, 2 confetti, 3 sparkle
  final double spin;
  _P(this.x, this.y, this.vx, this.vy, this.max, this.size, this.color, this.kind, {this.spin = 0}) : life = max;
}

class _Popup {
  final String text;
  double x, y, life;
  final Color color;
  _Popup(this.text, this.x, this.y, this.color) : life = 1;
}

/// Effects shared between the state (which updates them) and the painter.
class _Fx {
  final particles = <_P>[];
  final popups = <_Popup>[];
  double shake = 0, flash = 0, clock = 0;
  final _rng = math.Random(5);

  void burst(double x, double y, int n, List<Color> colors, {int kind = 1, double speed = 4, double up = 0, double size = .12, double life = .6}) {
    for (var i = 0; i < n; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      final v = speed * (.4 + _rng.nextDouble() * .6);
      particles.add(
        _P(
          x,
          y,
          math.cos(a) * v,
          math.sin(a) * v + up,
          life * (.7 + _rng.nextDouble() * .6),
          size * (.6 + _rng.nextDouble() * .8),
          colors[_rng.nextInt(colors.length)],
          kind,
          spin: _rng.nextDouble() * 10 - 5,
        ),
      );
    }
  }

  void update(double dt, double scroll) {
    clock += dt;
    shake = math.max(0, shake - dt * 3.5);
    flash = math.max(0, flash - dt * 4);
    for (final p in particles) {
      p.life -= dt;
      p.x += (p.vx - scroll) * dt;
      p.y += p.vy * dt;
      if (p.kind == 2) {
        p.vy -= 6 * dt;
        p.vx *= 1 - dt * .8;
      } else if (p.kind == 0) {
        p.vx *= 1 - dt * 3;
        p.vy *= 1 - dt * 3;
      } else {
        p.vy -= 3 * dt;
      }
    }
    particles.removeWhere((p) => p.life <= 0);
    for (final p in popups) {
      p.life -= dt * .9;
      p.y += dt * 1.2;
      p.x -= scroll * dt * .5;
    }
    popups.removeWhere((p) => p.life <= 0);
  }
}

const _milestones = [
  'Look at you go!',
  'Unstoppable!',
  'Main-character energy',
  'Proud of you',
  'Cramps who?',
  'Legend behaviour',
  'You\'re glowing',
  'Still going strong',
];

class BuddyHopPage extends StatefulWidget {
  /// Seed for tests; random otherwise.
  final int? seed;

  /// Plays by itself (simple timing, like the fairness test): for
  /// screenshots of later stages and for tests.
  @visibleForTesting
  final bool autopilot;

  /// Game seconds after which the autopilot stops playing (so a test run
  /// can end).
  @visibleForTesting
  final double autopilotFor;
  const BuddyHopPage({super.key, this.seed, this.autopilot = false, this.autopilotFor = double.infinity});
  @override
  State<BuddyHopPage> createState() => _BuddyHopPageState();
}

class _BuddyHopPageState extends State<BuddyHopPage> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_onTick);
  final _frame = ValueNotifier<int>(0);
  final _fx = _Fx();
  HopWorld? world;
  _Phase phase = _Phase.ready;
  Pace? pace;
  Duration _last = Duration.zero;
  ui.Image? _buddyImage;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _newBest = false;
  int _nextMilestone = 100, _milestoneIndex = 0;

  // Banners, tips and postcards, timed on the effects clock.
  String? _banner, _bannerSub;
  double _bannerUntil = 0;
  String? _tip;
  IconData _tipIcon = Icons.touch_app_rounded;
  double _tipUntil = 0;
  final _tipsShown = <String>{};
  final _toasts = <Postcard>[];
  double _toastUntil = 0;
  final _earnedThisRun = <Postcard>[];
  Set<String> _owned = {};
  bool _jumped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A runner wants a wide view ahead: the game turns sideways and hides
    // the system bars; both are put back on the way out.
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadBuddy();
    // Only ever add: settings read back from storage can lag behind what
    // was just earned, and must never make a postcard look new again.
    _owned = {..._owned, ...((scope.settings['hopCards'] as List?) ?? const []).map((e) => '$e')};
    _best = math.max(_best, (scope.settings['hopBest'] as num?)?.toInt() ?? 0);
  }

  void _loadBuddy() {
    final buddy = Buddy.from(AppScope.of(context).settings);
    final stream = AssetImage(buddy.asset).resolve(createLocalImageConfiguration(context));
    if (_stream?.key == stream.key) return;
    if (_listener != null) _stream?.removeListener(_listener!);
    _listener = ImageStreamListener((info, _) {
      if (mounted) setState(() => _buddyImage = info.image);
    });
    _stream = stream..addListener(_listener!);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    if (_listener != null) _stream?.removeListener(_listener!);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && phase == _Phase.playing) _pause();
  }

  AppScope get scope => AppScope.of(context);
  int _best = 0;
  int get best => _best;
  Buddy get buddy => Buddy.from(scope.settings);
  bool get _reduced => Motion.reduced(context);

  Pace _defaultPace() {
    final saved = Pace.values.where((p) => p.name == scope.settings['hopPace']).firstOrNull;
    if (saved != null) return saved;
    // Distraction from pain works through challenge: in cold-pressor
    // studies, harder game settings raised pain tolerance more than easy
    // ones. So the first run is Lively; Gentle is one tap away for tired days.
    return Pace.lively;
  }

  void _start() {
    final p = pace ?? _defaultPace();
    final w = HopWorld(pace: p, seed: widget.seed);
    w.onEvent = _onEvent;
    _fx.particles.clear();
    _fx.popups.clear();
    _earnedThisRun.clear();
    _toasts.clear();
    _nextMilestone = 100;
    _jumped = false;
    _banner = null;
    setState(() {
      world = w;
      phase = _Phase.playing;
      _newBest = false;
    });
    _showTip('Tap anywhere to hop', Icons.touch_app_rounded, 3.5);
    _last = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
    if (scope.settings['hopPace'] != p.name) scope.setSetting('hopPace', p.name);
  }

  void _pause() {
    _ticker.stop();
    world?.release();
    setState(() => phase = _Phase.paused);
  }

  void _resume() {
    _last = Duration.zero;
    _ticker.start();
    setState(() => phase = _Phase.playing);
  }

  void _showTip(String text, IconData icon, [double seconds = 2.8]) {
    _tip = text;
    _tipIcon = icon;
    _tipUntil = _fx.clock + seconds;
  }

  void _onEvent(String e) {
    final w = world!;
    final t = context.tone;
    final feet = (HopWorld.buddyX, w.y);
    switch (e) {
      case 'jump':
        HapticFeedback.selectionClick();
        if (!_jumped) {
          _jumped = true;
          if (_tip == 'Tap anywhere to hop') _showTip('Hold to hop higher', Icons.north_rounded, 2.2);
        }
        _fx.burst(feet.$1, feet.$2 + .05, 5, [Colors.white], kind: 0, speed: 1.6, size: .16, life: .35);
      case 'flap':
        HapticFeedback.selectionClick();
        _fx.burst(feet.$1 - .3, feet.$2 + .4, 4, [Colors.white, const Color(0xFFFFF3B0)], kind: 3, speed: 1.5, size: .1, life: .4);
      case 'land':
        _fx.burst(feet.$1, feet.$2 + .04, 7, [Colors.white], kind: 0, speed: 2.2, size: .18, life: .4);
      case 'cloud':
        HapticFeedback.lightImpact();
        _fx.popups.add(_Popup('Comfy!', HopWorld.buddyX + .4, w.y + 1.6, t.fertile));
      case 'heart':
        HapticFeedback.lightImpact();
        final h = w.lastTaken!;
        _fx.burst(h.x, h.y, 9, [t.periodVivid, const Color(0xFFFFB3CC), const Color(0xFFFFE08A)], speed: 3.2, size: .1, life: .5);
        _fx.popups.add(_Popup('+5', h.x, h.y + .4, t.period));
      case 'bee':
        break;
      case 'shield':
        HapticFeedback.mediumImpact();
        _fx.burst(feet.$1, feet.$2 + .5, 16, [const Color(0xFF9AD8FF), Colors.white, const Color(0xFFD7B4FF)], speed: 4, size: .12, life: .6);
        _fx.popups.add(_Popup('Saved!', HopWorld.buddyX, w.y + 1.7, const Color(0xFF2F7FC0)));
      case 'bump':
        HapticFeedback.mediumImpact();
        if (!_reduced) _fx.shake = 1;
        _fx.flash = 1;
        _fx.burst(feet.$1, feet.$2 + .5, 10, [const Color(0xFFFFD1DC), Colors.white], kind: 1, speed: 3, size: .12, life: .5);
        _fx.popups.add(_Popup(w.lives > 0 ? 'Oops!' : 'Oof', HopWorld.buddyX, w.y + 1.6, t.inkSoft));
      case 'power:wings':
        HapticFeedback.mediumImpact();
        _showTip('Wings! Tap to flap', Icons.air_rounded);
        _fx.burst(feet.$1, feet.$2 + .5, 14, [const Color(0xFFFFF3B0), Colors.white], kind: 3, speed: 3, size: .12, life: .7);
      case 'power:shield':
        HapticFeedback.mediumImpact();
        _showTip('Bubble shield: the next bump is on us', Icons.bubble_chart_rounded);
        _fx.burst(feet.$1, feet.$2 + .5, 14, [const Color(0xFF9AD8FF), Colors.white], kind: 3, speed: 3, size: .12, life: .7);
      case 'power:magnet':
        HapticFeedback.mediumImpact();
        _showTip('Heart magnet: hearts come to you', Icons.favorite_rounded);
        _fx.burst(feet.$1, feet.$2 + .5, 14, [t.periodVivid, Colors.white], kind: 3, speed: 3, size: .12, life: .7);
      case 'over':
        HapticFeedback.heavyImpact();
        WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    }
  }

  void _checkPostcards({bool over = false}) {
    final w = world!;
    final ctx = PostcardContext(onPeriod: scope.state.status == Status.onPeriod, runOver: over);
    final fresh = newlyEarned(w, ctx, _owned);
    if (fresh.isEmpty) return;
    _owned = {..._owned, ...fresh.map((p) => p.id)};
    _earnedThisRun.addAll(fresh.where((p) => !_earnedThisRun.contains(p)));
    if (!over) {
      _toasts.addAll(fresh);
      HapticFeedback.mediumImpact();
      final c = context.tone;
      _fx.burst(
        HopWorld.buddyX + 2,
        3.2,
        24,
        [c.periodVivid, c.fertileVivid, const Color(0xFFFFC857), const Color(0xFF5FC9A8)],
        kind: 2,
        speed: 5,
        up: 3,
        size: .13,
        life: 1.6,
      );
    }
    scope.setSetting('hopCards', [
      for (final p in postcards)
        if (_owned.contains(p.id)) p.id,
    ]);
  }

  void _finish() {
    if (!mounted) return;
    _ticker.stop();
    _checkPostcards(over: true);
    final s = world!.score;
    _newBest = s > best;
    if (_newBest) {
      _best = s;
      scope.setSetting('hopBest', s);
    }
    setState(() => phase = _Phase.over);
  }

  void _onTick(Duration elapsed) {
    final w = world;
    if (w == null) return;
    final dt = (_last == Duration.zero ? 0.0 : (elapsed - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = elapsed;
    if (widget.autopilot && w.time < widget.autopilotFor) _autopilot(w);
    w.advance(dt);
    _fx.update(dt, w.speed);

    // Trot sparkles while a held hop is rising.
    if (w.boosting && !_reduced) {
      _fx.burst(HopWorld.buddyX - .2, w.y + .1, 1, [const Color(0xFFFFE08A), Colors.white], kind: 3, speed: .8, size: .09, life: .4);
    }

    // Milestones every 100 points: a kind line and confetti.
    if (w.score >= _nextMilestone) {
      _banner = '$_nextMilestone points';
      _bannerSub = _milestones[_milestoneIndex++ % _milestones.length];
      _bannerUntil = _fx.clock + 2.2;
      _nextMilestone += 100;
      final c = context.tone;
      _fx.burst(
        HopWorld.buddyX + 2.5,
        3.6,
        30,
        [c.periodVivid, c.fertileVivid, const Color(0xFFFFC857), const Color(0xFF5FC9A8), Colors.white],
        kind: 2,
        speed: 6,
        up: 3,
        size: .13,
        life: 1.8,
      );
      HapticFeedback.lightImpact();
    }

    // First-time tips, when the thing is on screen.
    if (!_tipsShown.contains('cloud') && w.platforms.any((p) => p.x < 9)) {
      _tipsShown.add('cloud');
      _showTip('A cloud! Hold to hop up onto it', Icons.cloud_rounded);
    }
    if (!_tipsShown.contains('bee') && w.bees.any((b) => b.x < 9)) {
      _tipsShown.add('bee');
      _showTip('Bees buzz high: stay low and let them pass', Icons.emoji_nature_rounded);
    }
    if (!_tipsShown.contains('power') && w.powers.any((p) => p.x < 9)) {
      _tipsShown.add('power');
      _showTip('Hop into the bubble for a surprise', Icons.auto_awesome_rounded);
    }

    if (_frame.value % 6 == 0) _checkPostcards();
    if (_toasts.isNotEmpty && _fx.clock > _toastUntil) {
      if (_toastUntil > 0) _toasts.removeAt(0);
      _toastUntil = _toasts.isEmpty ? 0 : _fx.clock + 3.6;
    }
    _frame.value++;
  }

  Obstacle? _target;
  void _autopilot(HopWorld w) {
    final next = w.obstacles.where((o) => o.x + o.width > HopWorld.buddyX - .5).fold<Obstacle?>(null, (a, o) => a == null || o.x < a.x ? o : a);
    if (w.flying) {
      if (w.vy < -1 && w.y < 2.6) w.press();
      w.release();
      return;
    }
    final cloud = w.platforms.where((p) => p.x > HopWorld.buddyX && p.x - HopWorld.buddyX < w.speed * .32).firstOrNull;
    final power = w.powers.where((p) => !p.taken && p.x - HopWorld.buddyX < w.speed * .28 && p.x > HopWorld.buddyX).firstOrNull;
    if (w.onGround && (cloud != null || power != null) && w.standingOn == null) {
      w.press();
      if (power != null) w.release();
      return;
    }
    if (next != null && w.onGround && !identical(next, _target)) {
      final up = HopPhysics.airtime() / 2;
      if (next.x - HopWorld.buddyX <= w.speed * up - next.width / 2) {
        w.press();
        _target = next;
      }
    }
    if (w.vy < 0) w.release();
  }

  Future<void> _openGallery() => showPostcards(context, _owned);

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final w = world;
    final reduced = _reduced;
    return Scaffold(
      backgroundColor: t.bg,
      body: LayoutBuilder(
        builder: (context, box) {
          final geo = _Geo(box.biggest);
          final s = geo.sprite;
          final showHero = phase == _Phase.ready;
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: Semantics(
                  label: phase == _Phase.playing ? 'Game area. Tap to hop, hold to hop higher.' : null,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: phase == _Phase.playing ? (_) => w?.press() : null,
                    onPointerUp: phase == _Phase.playing ? (_) => w?.release() : null,
                    onPointerCancel: phase == _Phase.playing ? (_) => w?.release() : null,
                    child: CustomPaint(
                      painter: _HopPainter(
                        world: w,
                        image: _buddyImage,
                        foot: buddy.foot,
                        tone: t,
                        reduced: reduced,
                        fx: _fx,
                        drawBuddy: !showHero,
                        resting: phase == _Phase.over,
                        label: context.type.titleLarge ?? const TextStyle(),
                        repaint: _frame,
                      ),
                    ),
                  ),
                ),
              ),
              if (showHero)
                Positioned(
                  left: HopWorld.buddyX * geo.u - s / 2,
                  top: geo.ground - s * BuddyFigure.heightRatio,
                  child: Hero(
                    tag: buddyHeroTag,
                    child: BuddyFigure(buddy, size: s),
                  ),
                ),
              // Top bar: close, score and lives, pause.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
                    child: Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _RoundButton(icon: Icons.close_rounded, tooltip: 'Back to Today', onPressed: () => Navigator.of(context).maybePop()),
                            const Spacer(),
                            if (w != null && phase != _Phase.ready)
                              ValueListenableBuilder<int>(
                                valueListenable: _frame,
                                builder: (_, _, _) => _Hud(world: w, buddy: buddy),
                              ),
                            const Spacer(),
                            if (phase == _Phase.playing || phase == _Phase.paused)
                              _RoundButton(
                                icon: phase == _Phase.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                tooltip: phase == _Phase.paused ? 'Resume' : 'Pause',
                                onPressed: phase == _Phase.playing ? _pause : _resume,
                              )
                            else
                              const SizedBox(width: 48),
                          ],
                        ),
                        if (phase == _Phase.playing)
                          ValueListenableBuilder<int>(
                            valueListenable: _frame,
                            builder: (_, _, _) {
                              final toast = _toasts.isEmpty || _toastUntil == 0 ? null : _toasts.first;
                              return AnimatedSwitcher(
                                duration: Motion.of(context, const Duration(milliseconds: 280)),
                                transitionBuilder: (c, a) => SlideTransition(
                                  position: Tween(begin: const Offset(0, -.4), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
                                  child: FadeTransition(opacity: a, child: c),
                                ),
                                child: toast == null
                                    ? const SizedBox(key: ValueKey('none'), height: 0)
                                    : Padding(
                                        key: ValueKey(toast.id),
                                        padding: const EdgeInsets.only(top: Space.sm),
                                        child: _PostcardToast(card: toast),
                                      ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // Milestone banner and tips.
              if (phase == _Phase.playing)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ValueListenableBuilder<int>(
                      valueListenable: _frame,
                      builder: (_, _, _) {
                        // Sideways there is one message lane under the score:
                        // a new postcard wins, then the banner, then a tip.
                        final toastOn = _toasts.isNotEmpty && _toastUntil > 0;
                        final lane = geo.landscape;
                        final bannerOn = _banner != null && _fx.clock < _bannerUntil && !(lane && toastOn);
                        final tipOn = _tip != null && _fx.clock < _tipUntil && !(lane && (toastOn || bannerOn));
                        return Stack(
                          children: [
                            Positioned(
                              left: Space.lg,
                              right: Space.lg,
                              top: lane ? geo.size.height * .2 : geo.size.height * .3,
                              child: AnimatedOpacity(
                                opacity: bannerOn ? 1 : 0,
                                duration: Motion.of(context, const Duration(milliseconds: 240)),
                                child: AnimatedScale(
                                  scale: bannerOn ? 1 : .8,
                                  curve: Curves.easeOutBack,
                                  duration: Motion.of(context, const Duration(milliseconds: 320)),
                                  child: _Banner(title: _banner ?? '', sub: _bannerSub ?? ''),
                                ),
                              ),
                            ),
                            Positioned(
                              left: Space.lg,
                              right: Space.lg,
                              top: lane ? geo.size.height * .22 : geo.ground - geo.u * 3.6,
                              child: AnimatedOpacity(
                                opacity: tipOn ? 1 : 0,
                                duration: Motion.of(context, const Duration(milliseconds: 220)),
                                child: Center(
                                  child: _TipPill(text: _tip ?? '', icon: _tipIcon, clock: reduced ? 0 : _fx.clock),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              if (phase == _Phase.ready && geo.landscape) ...[
                Positioned(
                  left: Space.xl,
                  right: geo.sidePanel + Space.xl,
                  top: geo.size.height * .1,
                  child: SafeArea(bottom: false, child: _Title(buddy: buddy, best: best)),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: geo.sidePanel + MediaQuery.paddingOf(context).right,
                  child: _SidePanel(
                    child: _ReadyControls(
                      buddy: buddy,
                      pace: pace ?? _defaultPace(),
                      owned: _owned.length,
                      onPace: (p) => setState(() => pace = p),
                      onStart: _start,
                      onGallery: _openGallery,
                    ),
                  ),
                ),
              ],
              if (phase == _Phase.ready && !geo.landscape) ...[
                Positioned(
                  left: Space.xl,
                  right: Space.xl,
                  top: geo.size.height * .13,
                  child: _Title(buddy: buddy, best: best),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  top: geo.ground + geo.u * .5,
                  child: _GroundPanel(
                    child: _ReadyControls(
                      buddy: buddy,
                      pace: pace ?? _defaultPace(),
                      owned: _owned.length,
                      onPace: (p) => setState(() => pace = p),
                      onStart: _start,
                      onGallery: _openGallery,
                    ),
                  ),
                ),
              ],
              if (phase == _Phase.paused)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: .35),
                    child: SafeArea(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(Space.xl),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Panel(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text('Paused', style: context.type.headlineMedium, textAlign: TextAlign.center),
                                  ),
                                  const SizedBox(height: Space.xs),
                                  Text(
                                    '${buddy.label} is catching their breath.',
                                    style: context.type.bodyMedium?.copyWith(color: t.inkSoft),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: Space.lg),
                                  FilledButton(onPressed: _resume, child: const Text('Keep playing')),
                                  const SizedBox(height: Space.sm),
                                  OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back to Today')),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (phase == _Phase.over && w != null)
                Positioned.fill(
                  child: _OverSheet(
                    landscape: geo.landscape,
                    buddy: buddy,
                    score: w.score,
                    hearts: w.heartsTaken,
                    best: math.max(best, w.score),
                    newBest: _newBest,
                    earned: List.of(_earnedThisRun),
                    owned: _owned.length,
                    onAgain: _start,
                    onGallery: _openGallery,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  const _RoundButton({required this.icon, required this.tooltip, required this.onPressed});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: t.card.withValues(alpha: .92),
        foregroundColor: t.ink,
        fixedSize: const Size(48, 48),
        elevation: 2,
        shadowColor: Colors.black26,
      ),
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }
}

/// Score in the middle; lives as three little buddy faces; active power-ups.
class _Hud extends StatelessWidget {
  final HopWorld world;
  final Buddy buddy;
  const _Hud({required this.world, required this.buddy});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final w = world;
    final powers = <(IconData, double?, Color)>[
      if (w.flying) (Icons.air_rounded, w.wingTime / HopPhysics.wingTime, const Color(0xFFE0A100)),
      if (w.magnetTime > 0) (Icons.favorite_rounded, w.magnetTime / HopPhysics.magnetTime, t.period),
      if (w.shield) (Icons.bubble_chart_rounded, null, const Color(0xFF2F7FC0)),
    ];
    return Semantics(
      label: 'Score ${w.score}, ${w.lives} ${w.lives == 1 ? 'life' : 'lives'} left',
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(Space.md, 6, Space.md, 6),
            decoration: BoxDecoration(
              color: t.card.withValues(alpha: .92),
              borderRadius: BorderRadius.circular(Radii.pill),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .12), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < HopWorld.startLives; i++) Opacity(opacity: i < w.lives ? 1 : .22, child: BuddySprite(buddy, size: 22)),
                const SizedBox(width: Space.sm),
                Text(
                  '${w.score}',
                  style: context.type.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [ui.FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
          if (powers.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (icon, left, color) in powers)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: t.card.withValues(alpha: .92), shape: BoxShape.circle),
                    child: SizedBox.square(
                      dimension: 22,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (left != null)
                            CircularProgressIndicator(value: left.clamp(0, 1), strokeWidth: 2.5, color: color, backgroundColor: color.withValues(alpha: .15)),
                          Icon(icon, size: 14, color: color),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final String title, sub;
  const _Banner({required this.title, required this.sub});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.md),
        decoration: BoxDecoration(
          color: t.card.withValues(alpha: .95),
          borderRadius: BorderRadius.circular(Radii.lg),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .15), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title.toUpperCase(), style: context.type.labelMedium?.copyWith(letterSpacing: 1.4, color: t.period)),
            const SizedBox(height: 2),
            Text(
              sub,
              style: context.type.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _TipPill extends StatelessWidget {
  final String text;
  final IconData icon;
  final double clock;
  const _TipPill({required this.text, required this.icon, required this.clock});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final bob = math.sin(clock * 6) * 3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
      decoration: BoxDecoration(color: t.ink.withValues(alpha: .88), borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.translate(
            offset: Offset(0, bob),
            child: Icon(icon, size: 20, color: t.card),
          ),
          const SizedBox(width: Space.sm),
          Flexible(
            child: Text(
              text,
              style: context.type.titleSmall?.copyWith(color: t.card),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _PostcardToast extends StatelessWidget {
  final Postcard card;
  const _PostcardToast({required this.card});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Semantics(
      liveRegion: true,
      label: 'New postcard: ${card.title}. ${card.message}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(Space.sm),
          decoration: BoxDecoration(
            color: t.card,
            borderRadius: BorderRadius.circular(Radii.md),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Row(
            children: [
              ClipRRect(borderRadius: BorderRadius.circular(Radii.sm), child: _ArtImage.card(card, size: 64)),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'NEW POSTCARD',
                      style: context.type.labelSmall?.copyWith(letterSpacing: 1.2, color: t.period, fontWeight: FontWeight.w700),
                    ),
                    Text(card.title, style: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text(
                      card.message,
                      style: context.type.bodySmall?.copyWith(color: t.inkSoft),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A postcard's picture: the owner's illustration filling the square, or a
/// 3D sticker centred on a soft gradient.
class _ArtImage extends StatelessWidget {
  final String asset;
  final bool sticker;
  final double size;
  final bool locked;
  _ArtImage.card(Postcard p, {required this.size, this.locked = false}) : asset = p.asset, sticker = p.art == null;
  _ArtImage.art(Artwork a, {required this.size}) : asset = a.asset, sticker = false, locked = false;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
    final inner = sticker ? size * .72 : size;
    Widget img = Image(
      image: ResizeImage(AssetImage(asset), width: math.min(sticker ? 256 : 600, (inner * dpr).round()), allowUpscaling: false),
      width: inner,
      height: inner,
      fit: sticker ? BoxFit.contain : BoxFit.cover,
      gaplessPlayback: true,
    );
    if (sticker) {
      img = DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-.3, -.4),
            radius: 1.1,
            colors: t.dark ? [const Color(0xFF3A2B45), const Color(0xFF231B2B)] : [const Color(0xFFFFF4F8), const Color(0xFFF3E3F8)],
          ),
        ),
        child: Center(child: img),
      );
    }
    if (locked) {
      img = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: size * .08, sigmaY: size * .08),
        child: ColorFiltered(colorFilter: const ColorFilter.matrix(_grey), child: img),
      );
    }
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: ClipRect(child: img),
      ),
    );
  }
}

const _grey = <double>[
  .3, .5, .1, 0, 40, //
  .3, .5, .1, 0, 40,
  .3, .5, .1, 0, 40,
  0, 0, 0, .55, 0,
];

class _Title extends StatelessWidget {
  final Buddy buddy;
  final int best;
  const _Title({required this.buddy, required this.best});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Column(
      children: [
        Semantics(
          header: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Buddy Hop',
              style: context.type.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: t.ink, letterSpacing: -.5),
            ),
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(
          best > 0 ? 'Your best: $best' : 'Hop, float and catch hearts with ${buddy.label}',
          style: context.type.titleSmall?.copyWith(color: t.ink),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// A card that rises from the ground, holding the controls.
class _GroundPanel extends StatelessWidget {
  final Widget child;
  const _GroundPanel({required this.child});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.lg)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .14), blurRadius: 20, offset: const Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.md), child: child),
      ),
    );
  }
}

/// The landscape version: a card along the right edge.
class _SidePanel extends StatelessWidget {
  final Widget child;
  const _SidePanel({required this.child});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(Radii.lg)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .14), blurRadius: 20, offset: const Offset(-4, 0))],
      ),
      child: SafeArea(
        left: false,
        child: Center(
          child: SingleChildScrollView(padding: const EdgeInsets.all(Space.lg), child: child),
        ),
      ),
    );
  }
}

class _ReadyControls extends StatelessWidget {
  final Buddy buddy;
  final Pace pace;
  final int owned;
  final ValueChanged<Pace> onPace;
  final VoidCallback onStart, onGallery;
  const _ReadyControls({required this.buddy, required this.pace, required this.owned, required this.onPace, required this.onStart, required this.onGallery});
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<Pace>(
          segments: const [
            ButtonSegment(value: Pace.gentle, label: Text('Gentle'), icon: Icon(Icons.spa_outlined)),
            ButtonSegment(value: Pace.lively, label: Text('Lively'), icon: Icon(Icons.bolt_outlined)),
          ],
          selected: {pace},
          onSelectionChanged: (s) => onPace(s.first),
        ),
        const SizedBox(height: Space.md),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            textStyle: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          onPressed: onStart,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Play'),
        ),
        const SizedBox(height: Space.xs),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Space.sm)),
              onPressed: onGallery,
              icon: const Icon(Icons.collections_bookmark_outlined, size: 18),
              label: Text('Postcards $owned/${postcards.length}'),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Space.sm)),
              onPressed: () => openBreathe(context, buddy),
              icon: const Icon(Icons.air_rounded, size: 18),
              label: Text('Breathe with ${buddy.label}'),
            ),
          ],
        ),
      ],
    );
  }
}

class _OverSheet extends StatefulWidget {
  final bool landscape;
  final Buddy buddy;
  final int score, hearts, best, owned;
  final bool newBest;
  final List<Postcard> earned;
  final VoidCallback onAgain, onGallery;
  const _OverSheet({
    required this.landscape,
    required this.buddy,
    required this.score,
    required this.hearts,
    required this.best,
    required this.owned,
    required this.newBest,
    required this.earned,
    required this.onAgain,
    required this.onGallery,
  });
  @override
  State<_OverSheet> createState() => _OverSheetState();
}

class _OverSheetState extends State<_OverSheet> with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _in.value = 1;
    } else if (!_in.isAnimating && _in.value == 0) {
      _in.forward();
    }
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final b = widget.buddy;
    final art = widget.newBest ? Artwork.twirl : Artwork.hotWaterBottle;
    final title = widget.newBest ? 'A new best!' : '${b.label} needs a little rest';
    final line = widget.newBest
        ? 'You beat your own record. Look at you go.'
        : widget.hearts >= 5
        ? 'All those hearts are yours to keep.'
        : 'Taking a break is self-care too.';
    return Stack(
      children: [
        // The dim lets taps through, so the close button above stays usable.
        Positioned.fill(
          child: IgnorePointer(
            child: FadeTransition(
              opacity: _in,
              child: ColoredBox(color: Colors.black.withValues(alpha: .25)),
            ),
          ),
        ),
        Align(
          alignment: widget.landscape ? Alignment.centerRight : Alignment.bottomCenter,
          child: SlideTransition(
            position: Tween(begin: widget.landscape ? const Offset(1, 0) : const Offset(0, 1), end: Offset.zero)
                .animate(CurvedAnimation(parent: _in, curve: Curves.easeOutCubic)),
            child: ConstrainedBox(
              constraints: widget.landscape
                  ? BoxConstraints(maxWidth: math.min(480, MediaQuery.sizeOf(context).width * .55) + MediaQuery.paddingOf(context).right)
                  : BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(context).height * .86),
              child: Container(
                height: widget.landscape ? double.infinity : null,
                decoration: BoxDecoration(
                  color: t.card,
                  borderRadius: widget.landscape
                      ? const BorderRadius.horizontal(left: Radius.circular(Radii.xl))
                      : const BorderRadius.vertical(top: Radius.circular(Radii.xl)),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .2), blurRadius: 24, offset: const Offset(0, -6))],
                ),
                child: SafeArea(
                  top: widget.landscape,
                  left: !widget.landscape,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(Space.xl, Space.lg, Space.xl, Space.lg),
                    child: Semantics(
                      liveRegion: true,
                      container: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              ClipRRect(borderRadius: BorderRadius.circular(Radii.md), child: _ArtImage.art(art, size: 84)),
                              const SizedBox(width: Space.lg),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Semantics(
                                      header: true,
                                      child: Text(title, style: context.type.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(line, style: context.type.bodyMedium?.copyWith(color: t.inkSoft)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.lg),
                          Row(
                            children: [
                              Expanded(
                                child: _Stat(value: '${widget.score}', label: 'points'),
                              ),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: _Stat(value: '${widget.hearts}', label: 'hearts'),
                              ),
                              const SizedBox(width: Space.sm),
                              Expanded(
                                child: _Stat(value: '${widget.best}', label: 'best', highlight: widget.newBest),
                              ),
                            ],
                          ),
                          // Sideways the actions come first, so Play again is in view without
                          // scrolling; the postcards follow.
                          if (widget.landscape) ...[
                          const SizedBox(height: Space.lg),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(56),
                              textStyle: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            onPressed: widget.onAgain,
                            icon: const Icon(Icons.replay_rounded),
                            label: const Text('Play again'),
                          ),
                          const SizedBox(height: Space.sm),
                          OutlinedButton.icon(
                            onPressed: () => openBreathe(context, b),
                            icon: const Icon(Icons.air_rounded, size: 18),
                            label: Text('Breathe with ${b.label} for a minute'),
                          ),
                          const SizedBox(height: Space.xs),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              TextButton.icon(
                                onPressed: widget.onGallery,
                                icon: const Icon(Icons.collections_bookmark_outlined, size: 18),
                                label: Text('Postcards ${widget.owned}/${postcards.length}'),
                              ),
                              TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back to Today')),
                            ],
                          ),
                          ],
                          if (widget.earned.isNotEmpty) ...[
                            const SizedBox(height: Space.lg),
                            Text(
                              widget.earned.length == 1 ? 'New postcard' : '${widget.earned.length} new postcards',
                              style: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: Space.sm),
                            for (final p in widget.earned)
                              Padding(
                                padding: const EdgeInsets.only(bottom: Space.sm),
                                child: _PostcardRow(card: p),
                              ),
                          ],
                          if (!widget.landscape) ...[
                          const SizedBox(height: Space.lg),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(56),
                              textStyle: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            onPressed: widget.onAgain,
                            icon: const Icon(Icons.replay_rounded),
                            label: const Text('Play again'),
                          ),
                          const SizedBox(height: Space.sm),
                          OutlinedButton.icon(
                            onPressed: () => openBreathe(context, b),
                            icon: const Icon(Icons.air_rounded, size: 18),
                            label: Text('Breathe with ${b.label} for a minute'),
                          ),
                          const SizedBox(height: Space.xs),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              TextButton.icon(
                                onPressed: widget.onGallery,
                                icon: const Icon(Icons.collections_bookmark_outlined, size: 18),
                                label: Text('Postcards ${widget.owned}/${postcards.length}'),
                              ),
                              TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back to Today')),
                            ],
                          ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String value, label;
  final bool highlight;
  const _Stat({required this.value, required this.label, this.highlight = false});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.md, horizontal: Space.sm),
      decoration: BoxDecoration(color: highlight ? t.periodSoft : t.raised, borderRadius: BorderRadius.circular(Radii.md)),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: context.type.headlineSmall?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [ui.FontFeature.tabularFigures()]),
            ),
          ),
          Text(
            label,
            style: context.type.bodySmall?.copyWith(color: t.ink),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _PostcardRow extends StatelessWidget {
  final Postcard card;
  const _PostcardRow({required this.card});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Semantics(
      container: true,
      label: 'Postcard: ${card.title}. ${card.message}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(Space.sm),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: t.dark ? [const Color(0xFF34202A), const Color(0xFF2B2238)] : [const Color(0xFFFCE4EC), const Color(0xFFF0E6FB)]),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(Radii.sm), child: _ArtImage.card(card, size: 64)),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.title, style: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  Text(card.message, style: context.type.bodySmall?.copyWith(color: t.ink)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The postcard gallery: earned cards in full colour, the rest blurred with
/// how to earn them.
Future<void> showPostcards(BuildContext context, Set<String> owned) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (c) {
    final t = c.tone;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      minChildSize: .5,
      maxChildSize: .95,
      builder: (c, scroll) => CustomScrollView(
        controller: scroll,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.md),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text('Postcards', style: c.type.headlineMedium)),
                  const SizedBox(height: 4),
                  Text(
                    '${owned.length} of ${postcards.length} collected. Each one is a little moment from Buddy Hop.',
                    style: c.type.bodyMedium?.copyWith(color: t.inkSoft),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisSpacing: Space.md,
                crossAxisSpacing: Space.md,
                childAspectRatio: .72,
              ),
              itemCount: postcards.length,
              itemBuilder: (c, i) {
                final p = postcards[i];
                final has = owned.contains(p.id);
                return Semantics(
                  button: has,
                  label: has ? 'Postcard: ${p.title}' : 'Locked postcard. ${p.hint}',
                  excludeSemantics: true,
                  child: Material(
                    color: t.raised,
                    borderRadius: BorderRadius.circular(Radii.md),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: has ? () => _openPostcard(c, p) : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (c, box) => Stack(
                                fit: StackFit.expand,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.cover,
                                    child: _ArtImage.card(p, size: box.maxWidth, locked: !has),
                                  ),
                                  if (!has) Center(child: Icon(Icons.lock_rounded, color: Colors.white.withValues(alpha: .95), size: 28)),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(Space.sm),
                            child: Text(
                              has ? p.title : p.hint,
                              style: (has ? c.type.titleSmall?.copyWith(fontWeight: FontWeight.w800) : c.type.bodySmall)?.copyWith(color: t.ink),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  },
);

Future<void> _openPostcard(BuildContext context, Postcard p) => showDialog<void>(
  context: context,
  builder: (c) {
    final size = MediaQuery.sizeOf(c);
    final wide = size.width > size.height;
    Widget picture(double side) => Semantics(image: true, label: p.description, child: _ArtImage.card(p, size: side));
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(p.title, style: c.type.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: Space.xs),
        Text(p.message, style: c.type.bodyLarge),
        const SizedBox(height: Space.sm),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
        ),
      ],
    );
    return Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      child: wide
          // Sideways: the picture beside the words, as tall as fits.
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  picture(math.min(300, size.height - 96)),
                  Flexible(
                    child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Space.xl, Space.lg, Space.lg, Space.sm), child: words),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(aspectRatio: 1, child: LayoutBuilder(builder: (c, box) => picture(box.maxWidth))),
                  Padding(padding: const EdgeInsets.fromLTRB(Space.xl, Space.lg, Space.lg, Space.sm), child: words),
                ],
              ),
            ),
    );
  },
);

/// One stretch of the sky journey.
class _Sky {
  final Color top, bottom, far, near, sun, ground1, ground2, grass;
  final double stars, clouds, moon;
  const _Sky(this.top, this.bottom, this.far, this.near, this.sun, this.ground1, this.ground2, this.grass, this.stars, this.clouds, this.moon);

  static _Sky lerp(_Sky a, _Sky b, double k) => _Sky(
    Color.lerp(a.top, b.top, k)!,
    Color.lerp(a.bottom, b.bottom, k)!,
    Color.lerp(a.far, b.far, k)!,
    Color.lerp(a.near, b.near, k)!,
    Color.lerp(a.sun, b.sun, k)!,
    Color.lerp(a.ground1, b.ground1, k)!,
    Color.lerp(a.ground2, b.ground2, k)!,
    Color.lerp(a.grass, b.grass, k)!,
    ui.lerpDouble(a.stars, b.stars, k)!,
    ui.lerpDouble(a.clouds, b.clouds, k)!,
    ui.lerpDouble(a.moon, b.moon, k)!,
  );
}

// Day, golden hour, dusk, starry night (then dawn again).
const _lightSkies = [
  _Sky(
    Color(0xFFFFD6E6),
    Color(0xFFFFF4EA),
    Color(0xFFF6CFE0),
    Color(0xFFCDE8D2),
    Color(0xFFFFC9A8),
    Color(0xFFB7DDB8),
    Color(0xFFE6F2E0),
    Color(0xFF8CC79A),
    0,
    .9,
    0,
  ),
  _Sky(
    Color(0xFFFFC3A0),
    Color(0xFFFFEBC9),
    Color(0xFFF2B9A8),
    Color(0xFFC6DCA6),
    Color(0xFFFFA65C),
    Color(0xFFBCD9A0),
    Color(0xFFE9EFD2),
    Color(0xFF8DBA72),
    0,
    .8,
    0,
  ),
  _Sky(
    Color(0xFF7E62AE),
    Color(0xFFF5A3B5),
    Color(0xFF8A649F),
    Color(0xFF5F8F7A),
    Color(0xFFFF8FA3),
    Color(0xFF6E9A7E),
    Color(0xFF9DB7A2),
    Color(0xFF5F8F70),
    .45,
    .45,
    0,
  ),
  _Sky(
    Color(0xFF1C1838),
    Color(0xFF45325F),
    Color(0xFF3B2A4C),
    Color(0xFF2F3A3A),
    Color(0xFFF3E6C8),
    Color(0xFF2B3B30),
    Color(0xFF1E2822),
    Color(0xFF3E5A44),
    1,
    .14,
    1,
  ),
];
// Dark theme: night, deep blue night, plum aurora.
const _darkSkies = [
  _Sky(
    Color(0xFF1E1830),
    Color(0xFF3A2440),
    Color(0xFF3B2A4C),
    Color(0xFF2F3A3A),
    Color(0xFFF3E6C8),
    Color(0xFF243127),
    Color(0xFF1A221D),
    Color(0xFF3E5A44),
    .8,
    .1,
    1,
  ),
  _Sky(
    Color(0xFF121A36),
    Color(0xFF2E2F5A),
    Color(0xFF2C3260),
    Color(0xFF233A44),
    Color(0xFFE8ECF8),
    Color(0xFF1F3030),
    Color(0xFF162222),
    Color(0xFF355A52),
    1,
    .08,
    1,
  ),
  _Sky(
    Color(0xFF2A1838),
    Color(0xFF583055),
    Color(0xFF4A2D55),
    Color(0xFF2E3B3A),
    Color(0xFFFFD6E6),
    Color(0xFF283426),
    Color(0xFF1B231B),
    Color(0xFF44604A),
    .9,
    .12,
    1,
  ),
];

/// Draws the scene: sky, sun or moon, stars, clouds, two layers of hills
/// moving at different speeds (parallax), the ground with flowers, then
/// clouds to land on, obstacles, bees, power-ups, hearts, the buddy and the
/// effects.
class _HopPainter extends CustomPainter {
  final HopWorld? world;
  final ui.Image? image;
  final Color foot;
  final Tone tone;
  final bool reduced, drawBuddy, resting;

  /// The app's font, for pop-ups drawn on the canvas.
  final TextStyle label;
  final _Fx fx;
  _HopPainter({
    required this.world,
    required this.image,
    required this.foot,
    required this.tone,
    required this.reduced,
    required this.fx,
    required this.drawBuddy,
    required this.resting,
    required this.label,
    required Listenable repaint,
  }) : super(repaint: repaint);

  static const stage = 220.0;

  _Sky _sky(double dist) {
    final skies = tone.dark ? _darkSkies : _lightSkies;
    final s = dist / stage;
    final i = s.floor();
    final f = s - i;
    final k = Curves.easeInOut.transform(((f - .65) / .35).clamp(0.0, 1.0));
    return _Sky.lerp(skies[i % skies.length], skies[(i + 1) % skies.length], k);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = world;
    final g = _Geo(size);
    final u = g.u, ground = g.ground;
    final dist = w?.distance ?? 0;
    final sky = _sky(dist);
    final time = w?.time ?? 0;

    final shake = fx.shake;
    if (shake > 0) {
      canvas.save();
      canvas.translate(math.sin(fx.clock * 70) * shake * u * .12, math.cos(fx.clock * 53) * shake * u * .06);
    }

    // Sky.
    canvas.drawRect(
      Rect.fromLTWH(-20, -20, size.width + 40, ground + 40),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, ground), [sky.top, sky.bottom]),
    );

    // Stars.
    if (sky.stars > 0) {
      final star = Paint();
      for (var i = 0; i < 46; i++) {
        final x = (i * 97.13 % 1) * size.width + ((i * 37) % 11) * 3;
        final y = ((i * 53.7) % 1) * ground * .62 + ((i * 13) % 7) * 4;
        final tw = reduced ? 1.0 : .55 + .45 * math.sin(fx.clock * 2 + i);
        star.color = Colors.white.withValues(alpha: (sky.stars * tw * (i % 3 == 0 ? .95 : .6)).clamp(0, 1));
        canvas.drawCircle(Offset(x % size.width, y), i % 5 == 0 ? 1.8 : 1.1, star);
      }
    }

    // Sun or moon, with a soft glow.
    final sunC = Offset(size.width * .84, ground * .42);
    canvas.drawCircle(sunC, u * 2, Paint()..shader = ui.Gradient.radial(sunC, u * 2, [sky.sun.withValues(alpha: .45), sky.sun.withValues(alpha: 0)]));
    canvas.drawCircle(sunC, u * .8, Paint()..color = sky.sun);
    if (sky.moon > 0) {
      final crater = Paint()..color = Colors.black.withValues(alpha: .07 * sky.moon);
      canvas.drawCircle(sunC + Offset(-u * .25, -u * .15), u * .16, crater);
      canvas.drawCircle(sunC + Offset(u * .22, u * .2), u * .11, crater);
      canvas.drawCircle(sunC + Offset(u * .05, -u * .38), u * .07, crater);
    }

    // Background clouds (slowest). Drawn opaque into one translucent layer
    // so the puffs merge instead of showing their overlaps.
    final cOff = reduced ? 0.0 : dist * .12 * u;
    canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: sky.clouds));
    final puff = Paint()..color = Colors.white;
    for (var i = 0; i < 4; i++) {
      final span = size.width + 3 * u;
      final x = (i * span / 4 - cOff) % span - 1.5 * u;
      final y = size.height * (.12 + .07 * (i % 3));
      for (final (dx, dy, r) in [(0.0, 0.0, .55), (.55, -.15, .7), (1.15, 0.0, .5)]) {
        canvas.drawCircle(Offset(x + dx * u, y + dy * u), r * u, puff);
      }
    }
    canvas.restore();

    // Hills, far then near.
    void hills(double factor, double base, double amp, Color c) {
      final off = reduced ? 0.0 : dist * factor * u;
      final p = Path()..moveTo(-20, size.height);
      for (var x = -20.0; x <= size.width + 24; x += 6) {
        final s = (x + off) / u;
        p.lineTo(x, ground - base * u - amp * u * (math.sin(s * .45) * .6 + math.sin(s * .17 + 1) * .4));
      }
      p
        ..lineTo(size.width + 20, size.height)
        ..close();
      canvas.drawPath(p, Paint()..color = c);
    }

    hills(.25, 1.6, 1.0, sky.far);
    hills(.5, .7, .6, sky.near);

    // Ground: a soft gradient, a scalloped grass edge, flowers and tufts
    // moving with the obstacles.
    canvas.drawRect(
      Rect.fromLTRB(-20, ground, size.width + 20, size.height + 20),
      Paint()..shader = ui.Gradient.linear(Offset(0, ground), Offset(0, size.height), [sky.ground1, sky.ground2]),
    );
    final grass = Paint()..color = sky.grass;
    canvas.drawRect(Rect.fromLTRB(-20, ground, size.width + 20, ground + u * .14), grass);
    final scallop = u * .5;
    final sOff = (dist * u) % scallop;
    for (var x = -sOff - scallop; x < size.width + scallop; x += scallop) {
      canvas.drawCircle(Offset(x + scallop / 2, ground + u * .12), scallop * .36, grass);
    }
    final tick = Paint()
      ..color = sky.grass
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final span = size.width / u + 2;
    for (var i = 0; i < 26; i++) {
      final x = ((i * 1.73 - dist) % span + span) % span - 1;
      final y = ground + u * (.62 + (i * 7 % 5) * .32);
      final p = Offset(x * u, y);
      if (i % 3 == 0) {
        _flower(canvas, p, u * .1, [const Color(0xFFFFFFFF), const Color(0xFFFFB3CC), const Color(0xFFFFE08A)][i % 3 == 0 ? (i ~/ 3) % 3 : 0]);
      } else {
        canvas.drawLine(p, p + Offset(-u * .06, -u * .18), tick);
        canvas.drawLine(p, p + Offset(u * .07, -u * .15), tick);
      }
    }

    if (w != null) {
      for (final p in w.platforms) {
        _cloud(canvas, g, p);
      }
      for (final o in w.obstacles) {
        _obstacle(canvas, o, g.at(o.x, 0), u);
      }
      for (final b in w.bees) {
        _bee(canvas, g.at(b.x, b.yAt(time)), u, time);
      }
      for (final p in w.powers) {
        if (!p.taken) _power(canvas, g.at(p.x, p.y + (reduced ? 0 : math.sin(time * 3 + p.x) * .1)), u, p.kind, fx.clock);
      }
      for (final h in w.hearts) {
        if (!h.taken) _heart(canvas, g.at(h.x, h.y + (reduced ? 0 : math.sin(time * 4 + h.x) * .08)), u * .6, tone.periodVivid);
      }
    }

    if (drawBuddy) _drawBuddy(canvas, g, w);

    // Particles.
    for (final p in fx.particles) {
      final a = (p.life / p.max).clamp(0.0, 1.0);
      final c = g.at(p.x, p.y);
      switch (p.kind) {
        case 0:
          canvas.drawCircle(c, p.size * u * (1.6 - a * .6), Paint()..color = p.color.withValues(alpha: a * .7));
        case 2:
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(p.spin * (p.max - p.life));
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size * u * 1.4, height: p.size * u * .8), const Radius.circular(2)),
            Paint()..color = p.color.withValues(alpha: a.clamp(0, 1)),
          );
          canvas.restore();
        case 3:
          _sparkle(canvas, c, p.size * u * (.6 + a * .6), p.color.withValues(alpha: a));
        default:
          canvas.drawCircle(c, p.size * u * a, Paint()..color = p.color.withValues(alpha: a));
      }
    }

    // Pop-ups.
    for (final p in fx.popups) {
      final a = p.life.clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: p.text,
          style: label.copyWith(
            fontSize: u * .42,
            fontWeight: FontWeight.w900,
            color: p.color.withValues(alpha: a),
            shadows: [
              Shadow(
                color: Colors.white.withValues(alpha: a * .9),
                blurRadius: 0,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final c = g.at(p.x, p.y);
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }

    if (shake > 0) canvas.restore();

    if (fx.flash > 0) {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFF6F91).withValues(alpha: .16 * fx.flash));
    }
  }

  void _drawBuddy(Canvas canvas, _Geo g, HopWorld? w) {
    final u = g.u, s = g.sprite;
    final y = w?.y ?? 0;
    final vy = w?.vy ?? 0;
    final support = w?.support ?? 0;
    final grounded = w == null || (w.onGround && !w.flying);
    final running = grounded && !resting && w != null && !reduced;

    // Shadow on whatever is underneath.
    final above = (y - support).clamp(0.0, 4.0);
    final sh = 1 - math.min(.6, above / 4);
    canvas.drawOval(
      Rect.fromCenter(center: g.at(HopWorld.buddyX, support) + Offset(0, u * .04), width: s * .7 * sh, height: s * .14 * sh),
      Paint()..color = Colors.black.withValues(alpha: .18 * sh),
    );

    final phase = (w?.distance ?? 0) * 2.4;
    final bob = running ? (math.sin(phase).abs()) * s * .035 : 0.0;
    final lift = running ? math.sin(phase) : 0.0;

    double sx = 1, sy = 1, tilt = 0;
    if (w != null) {
      if (!grounded) {
        sy = 1 + (vy * .012).clamp(-.08, .12);
        sx = 1 / sy;
        tilt = (-vy * .018).clamp(-.22, .22);
      }
      if (w.squash > 0 && !reduced) {
        sy *= 1 - w.squash * .16;
        sx *= 1 + w.squash * .12;
      }
      if (resting) tilt = -.12;
    }

    final blinking = w != null && w.protectedFor > 0 && !w.over;
    final alpha = blinking ? (reduced ? .55 : ((w.protectedFor * 10).floor().isEven ? .4 : 1.0)) : 1.0;

    final feet = g.at(HopWorld.buddyX, y) - Offset(0, bob);
    canvas.saveLayer(Rect.fromCenter(center: feet - Offset(0, s * .6), width: s * 3, height: s * 3), Paint()..color = Colors.white.withValues(alpha: alpha));
    canvas.translate(feet.dx, feet.dy);
    canvas.rotate(tilt);

    // Shield: a soft glowing aura with orbiting sparkles.
    if (w != null && w.shield) {
      final c = Offset(0, -s * .55);
      canvas.drawCircle(
        c,
        s * .85,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            s * .85,
            [const Color(0x009AD8FF), const Color(0x339AD8FF), const Color(0x669AD8FF), const Color(0x009AD8FF)],
            [0, .6, .85, 1],
          ),
      );
      for (var i = 0; i < 3; i++) {
        final a = fx.clock * 2.2 + i * math.pi * 2 / 3;
        _sparkle(canvas, c + Offset(math.cos(a) * s * .7, math.sin(a) * s * .7), s * .08, Colors.white);
      }
    }
    // Wings behind the body, flapping.
    if (w != null && w.flying) {
      final flap = reduced ? .5 : (math.sin(fx.clock * (vy > 0 ? 26 : 10)) * .5 + .5);
      final fade = w.wingTime < 1.2 && !reduced ? ((w.wingTime * 8).floor().isEven ? .5 : 1.0) : 1.0;
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(side * s * .28, -s * .6);
        canvas.rotate(side * (-.5 + flap * .9));
        final wing = Path()
          ..moveTo(0, 0)
          ..cubicTo(side * s * .2, -s * .45, side * s * .7, -s * .4, side * s * .62, -s * .05)
          ..cubicTo(side * s * .55, s * .1, side * s * .25, s * .1, 0, 0)
          ..close();
        canvas.drawPath(wing, Paint()..color = Colors.white.withValues(alpha: .95 * fade));
        canvas.drawPath(
          wing,
          Paint()
            ..color = const Color(0xFFE0B84A).withValues(alpha: fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.2, s * .02),
        );
        canvas.restore();
      }
    }

    canvas.scale(sx, sy);
    FeetPainter.paintFeet(canvas, Offset.zero, s, foot, lift: lift);
    final img = image;
    final body = Rect.fromLTWH(-s / 2, -s - s * (BuddyFigure.heightRatio - 1) * .55, s, s);
    if (img != null) {
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), body, Paint()..filterQuality = FilterQuality.medium);
    } else {
      canvas.drawRRect(RRect.fromRectAndRadius(body.deflate(s * .1), Radius.circular(s * .3)), Paint()..color = tone.period);
    }
    if (resting) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'z z',
          style: label.copyWith(fontSize: s * .22, fontWeight: FontWeight.w800, color: tone.dark ? Colors.white70 : const Color(0xFF6B5A88)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(s * .35, -s * 1.25));
    }
    canvas.restore();
  }

  void _cloud(Canvas canvas, _Geo g, Platform p) {
    final u = g.u;
    final left = g.at(p.x, p.top), right = g.at(p.x + p.width, p.top);
    // Its shadow on the ground shows where it is.
    canvas.drawOval(
      Rect.fromLTRB(left.dx + u * .3, g.ground - u * .05, right.dx - u * .3, g.ground + u * .12),
      Paint()..color = Colors.black.withValues(alpha: .08),
    );
    final top = left.dy;
    final body = RRect.fromLTRBR(left.dx, top - u * .05, right.dx, top + u * .5, Radius.circular(u * .28));
    final white = Paint()..color = tone.dark ? const Color(0xFFE9E4F2) : Colors.white;
    final shade = Paint()..color = tone.dark ? const Color(0xFFBDB3CF) : const Color(0xFFE3E4F5);
    canvas.drawRRect(body.shift(Offset(0, u * .08)), shade);
    canvas.drawRRect(body, white);
    final n = (p.width / .8).floor();
    for (var i = 0; i < n; i++) {
      final x = left.dx + (i + .5) * (right.dx - left.dx) / n;
      canvas.drawCircle(Offset(x, top + u * .08), u * (.26 + (i % 2) * .08), white);
    }
    // A tiny face: clouds are friends here.
    final eye = Paint()..color = const Color(0xFF6B5A88);
    final mid = Offset((left.dx + right.dx) / 2, top + u * .24);
    canvas.drawCircle(mid + Offset(-u * .16, 0), u * .035, eye);
    canvas.drawCircle(mid + Offset(u * .16, 0), u * .035, eye);
    canvas.drawArc(
      Rect.fromCenter(center: mid + Offset(0, u * .03), width: u * .14, height: u * .1),
      .2,
      math.pi - .4,
      false,
      eye
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  void _bee(Canvas canvas, Offset c, double u, double time) {
    final r = Bee.radius * u;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx, c.dy + r * 4.2), width: r * 1.4, height: r * .3),
      Paint()..color = Colors.black.withValues(alpha: .06),
    );
    final flap = reduced ? 1.0 : (math.sin(time * 40) * .5 + .5);
    final wingP = Paint()..color = Colors.white.withValues(alpha: .8);
    canvas.drawOval(Rect.fromCenter(center: c + Offset(r * .1, -r * .95), width: r * 1.1, height: r * (.5 + .5 * flap)), wingP);
    canvas.drawOval(Rect.fromCenter(center: c + Offset(r * .55, -r * .8), width: r * .9, height: r * (.4 + .4 * flap)), wingP);
    final body = Rect.fromCenter(center: c, width: r * 2.2, height: r * 1.7);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(body, Radius.circular(r * .85)));
    canvas.drawRect(body, Paint()..color = const Color(0xFFFFCB3D));
    final stripe = Paint()..color = const Color(0xFF3A2E2A);
    for (final dx in [.05, .5]) {
      canvas.drawRect(Rect.fromLTWH(c.dx + r * dx - r * .1, body.top, r * .24, body.height), stripe);
    }
    canvas.restore();
    // Face looking left, towards the buddy, with rosy cheeks.
    canvas.drawCircle(c + Offset(-r * .55, -r * .15), r * .16, Paint()..color = const Color(0xFF3A2E2A));
    canvas.drawCircle(c + Offset(-r * .6, -r * .2), r * .05, Paint()..color = Colors.white);
    canvas.drawCircle(c + Offset(-r * .7, r * .25), r * .12, Paint()..color = const Color(0xFFFF9AA2).withValues(alpha: .8));
    canvas.drawPath(
      Path()
        ..moveTo(c.dx + r * 1.05, c.dy)
        ..lineTo(c.dx + r * 1.35, c.dy + r * .08)
        ..lineTo(c.dx + r * 1.05, c.dy + r * .18),
      Paint()..color = const Color(0xFF3A2E2A),
    );
  }

  void _power(Canvas canvas, Offset c, double u, PowerKind kind, double clock) {
    final r = u * .42;
    final pulse = reduced ? 1.0 : 1 + math.sin(clock * 5) * .06;
    final tint = switch (kind) {
      PowerKind.wings => const Color(0xFFFFE08A),
      PowerKind.shield => const Color(0xFF9AD8FF),
      PowerKind.magnet => const Color(0xFFFFB3CC),
    };
    canvas.drawCircle(c, r * 1.8 * pulse, Paint()..shader = ui.Gradient.radial(c, r * 1.8 * pulse, [tint.withValues(alpha: .55), tint.withValues(alpha: 0)]));
    canvas.drawCircle(c, r, Paint()..shader = ui.Gradient.radial(c + Offset(-r * .3, -r * .3), r * 1.3, [Colors.white, tint]));
    canvas.drawCircle(c + Offset(-r * .35, -r * .4), r * .16, Paint()..color = Colors.white.withValues(alpha: .9));
    final ink = Paint()..color = const Color(0xFF4B2E5C);
    switch (kind) {
      case PowerKind.wings:
        for (final side in [-1.0, 1.0]) {
          final p = Path()
            ..moveTo(c.dx, c.dy + r * .1)
            ..cubicTo(c.dx + side * r * .2, c.dy - r * .5, c.dx + side * r * .75, c.dy - r * .45, c.dx + side * r * .65, c.dy)
            ..cubicTo(c.dx + side * r * .55, c.dy + r * .2, c.dx + side * r * .2, c.dy + r * .25, c.dx, c.dy + r * .1)
            ..close();
          canvas.drawPath(p, ink);
        }
      case PowerKind.shield:
        _sparkle(canvas, c, r * .5, const Color(0xFF2F7FC0));
      case PowerKind.magnet:
        _heart(canvas, c + Offset(0, r * .05), r * .7, const Color(0xFFC2255C), shadow: false);
    }
  }

  void _flower(Canvas canvas, Offset c, double r, Color petal) {
    final p = Paint()..color = petal;
    for (var i = 0; i < 5; i++) {
      final a = i * math.pi * 2 / 5 - math.pi / 2;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * r, r * .62, p);
    }
    canvas.drawCircle(c, r * .5, Paint()..color = const Color(0xFFFFC233));
  }

  void _sparkle(Canvas canvas, Offset c, double r, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  void _obstacle(Canvas canvas, Obstacle o, Offset base, double u) {
    final w = o.width * u, h = o.height * u;
    final shadow = Paint()..color = Colors.black.withValues(alpha: .12);
    switch (o.kind) {
      case ObstacleKind.pebbles:
        canvas.drawOval(Rect.fromLTWH(base.dx - u * .05, base.dy - u * .07, w + u * .1, u * .16), shadow);
        final stone = Paint()..color = tone.dark ? const Color(0xFF8E8696) : const Color(0xFFB4A9B4);
        final stone2 = Paint()..color = tone.dark ? const Color(0xFF7A7282) : const Color(0xFF9E93A0);
        final light = Paint()..color = Colors.white.withValues(alpha: .45);
        canvas.drawOval(Rect.fromLTWH(base.dx, base.dy - h * .7, w * .62, h * .72), stone2);
        canvas.drawOval(Rect.fromLTWH(base.dx + w * .38, base.dy - h, w * .62, h * 1.02), stone);
        canvas.drawOval(Rect.fromLTWH(base.dx + w * .5, base.dy - h * .9, w * .22, h * .28), light);
        canvas.drawOval(Rect.fromLTWH(base.dx + w * .1, base.dy - h * .6, w * .16, h * .18), light);
      case ObstacleKind.bush:
        canvas.drawOval(Rect.fromLTWH(base.dx - u * .05, base.dy - u * .08, w + u * .1, u * .18), shadow);
        final dark = Paint()..color = tone.dark ? const Color(0xFF2F6446) : const Color(0xFF4E9A68);
        final leaf = Paint()..color = tone.dark ? const Color(0xFF3F7A57) : const Color(0xFF63B27E);
        final c = base + Offset(w / 2, 0);
        canvas.drawCircle(c + Offset(-w * .25, -h * .36), w * .3, dark);
        canvas.drawCircle(c + Offset(w * .25, -h * .36), w * .3, dark);
        canvas.drawCircle(c + Offset(-w * .22, -h * .42), w * .27, leaf);
        canvas.drawCircle(c + Offset(w * .22, -h * .42), w * .27, leaf);
        canvas.drawCircle(c + Offset(0, -h * .68), w * .33, leaf);
        canvas.drawCircle(c + Offset(-w * .1, -h * .8), w * .1, Paint()..color = Colors.white.withValues(alpha: .18));
        for (final (fx, fy, col) in [(-.25, .5, 0), (.18, .74, 1), (.3, .38, 2), (-.06, .92, 0)]) {
          _flower(canvas, c + Offset(w * fx, -h * fy), u * .07, [tone.periodVivid, const Color(0xFFFFFFFF), const Color(0xFFFFD166)][col]);
        }
      case ObstacleKind.puddle:
        final water = Paint()..color = tone.dark ? const Color(0xFF4F7FB0) : const Color(0xFF8EC3EE);
        final rim = Paint()..color = tone.dark ? const Color(0xFF3A5F85) : const Color(0xFF6FA8DA);
        canvas.drawOval(Rect.fromLTWH(base.dx - u * .04, base.dy - u * .12, w + u * .08, u * .3), rim);
        canvas.drawOval(Rect.fromLTWH(base.dx, base.dy - u * .1, w, u * .24), water);
        final ripple = reduced ? .5 : (world!.time * .8 + o.x * .1) % 1;
        canvas.drawOval(
          Rect.fromCenter(center: base + Offset(w * .55, u * .02), width: w * .5 * ripple, height: u * .1 * ripple),
          Paint()
            ..color = Colors.white.withValues(alpha: .6 * (1 - ripple))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
        canvas.drawOval(Rect.fromLTWH(base.dx + w * .18, base.dy - u * .06, w * .26, u * .06), Paint()..color = Colors.white.withValues(alpha: .7));
    }
  }

  void _heart(Canvas canvas, Offset c, double s, Color color, {bool shadow = true}) {
    final p = Path()
      ..moveTo(c.dx, c.dy + s * .35)
      ..cubicTo(c.dx - s * .9, c.dy - s * .2, c.dx - s * .35, c.dy - s * .75, c.dx, c.dy - s * .3)
      ..cubicTo(c.dx + s * .35, c.dy - s * .75, c.dx + s * .9, c.dy - s * .2, c.dx, c.dy + s * .35)
      ..close();
    if (shadow) {
      canvas.drawCircle(c, s * .9, Paint()..shader = ui.Gradient.radial(c, s * .9, [color.withValues(alpha: .35), color.withValues(alpha: 0)]));
      canvas.drawPath(p.shift(const Offset(0, 2)), Paint()..color = Colors.black.withValues(alpha: .12));
    }
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawCircle(c + Offset(-s * .22, -s * .28), s * .08, Paint()..color = Colors.white.withValues(alpha: .8));
  }

  @override
  bool shouldRepaint(_HopPainter old) => true;
}
