// Buddy Hop: a small, cosy runner starring the user's comfort buddy. It
// opens from the buddy peeking out of the cycle ring on Today: the buddy
// flies from the ring into the game (a shared-element transition), and
// back again when you leave.
//
// Controls are one finger anywhere: tap to hop, hold to hop higher. Hearts
// float over some obstacles and between others. Three lives, a moment of
// protection after a bump, a gentle pace by default on period days, and a
// kind word at the end instead of "game over". Best score is kept in the
// encrypted settings, like everything else. No network, no sound files.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../ui/illustration.dart';
import '../ui/scope.dart';
import '../ui/tokens.dart';
import 'breathe_page.dart';
import 'hop_engine.dart';

const buddyHeroTag = 'buddy-hop-hero';

/// Opens the game from [context] (Today's ring).
Future<void> openBuddyHop(BuildContext context) {
  final scope = AppScope.of(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 520),
      reverseTransitionDuration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 380),
      pageBuilder: (_, _, _) =>
          AppScope(logs: scope.logs, settings: scope.settings, vault: scope.vault, refresh: scope.refresh, lock: scope.lock, child: const BuddyHopPage()),
      transitionsBuilder: (_, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween(begin: .94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    ),
  );
}

/// The buddy peeking out of the ring centre: the game's front door.
class BuddyPeek extends StatelessWidget {
  final double size;
  const BuddyPeek({super.key, this.size = 56});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final buddy = Buddy.from(scope.settings);
    final t = context.tone;
    return Semantics(
      container: true,
      button: true,
      label: 'Play Buddy Hop with ${buddy.label}',
      excludeSemantics: true,
      child: InkResponse(
        radius: size * .7,
        onTap: () {
          HapticFeedback.lightImpact();
          openBuddyHop(context);
        },
        child: SizedBox.square(
          dimension: math.max(48, size + 8),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Hero(
                tag: buddyHeroTag,
                child: RoundBuddy(buddy: buddy, size: size, ring: t.card),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: t.ink,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.card, width: 2),
                  ),
                  child: Icon(Icons.play_arrow_rounded, size: 15, color: t.card),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RoundBuddy extends StatelessWidget {
  final Buddy buddy;
  final double size;
  final Color ring;
  const RoundBuddy({super.key, required this.buddy, required this.size, required this.ring});
  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: 3),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: ClipOval(
        child: Image(
          image: ResizeImage(AssetImage(buddy.asset), width: math.min(240, (size * dpr).round()), allowUpscaling: false),
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}

enum _Phase { ready, playing, paused, over }

class BuddyHopPage extends StatefulWidget {
  /// Seed for tests; random otherwise.
  final int? seed;
  const BuddyHopPage({super.key, this.seed});
  @override
  State<BuddyHopPage> createState() => _BuddyHopPageState();
}

class _BuddyHopPageState extends State<BuddyHopPage> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_onTick);
  final _frame = ValueNotifier<int>(0);
  HopWorld? world;
  _Phase phase = _Phase.ready;
  Pace? pace;
  Duration _last = Duration.zero;
  ui.Image? _buddyImage;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _newBest = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadBuddy();
  }

  void _loadBuddy() {
    final buddy = Buddy.from(AppScope.of(context).settings);
    final stream = ResizeImage(AssetImage(buddy.asset), width: 192, allowUpscaling: false).resolve(createLocalImageConfiguration(context));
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
  int get best => (scope.settings['hopBest'] as num?)?.toInt() ?? 0;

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
    setState(() {
      world = w;
      phase = _Phase.playing;
      _newBest = false;
    });
    _last = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
    if (scope.settings['hopPace'] != p.name) scope.setSetting('hopPace', p.name);
  }

  void _pause() {
    _ticker.stop();
    setState(() => phase = _Phase.paused);
  }

  void _resume() {
    _last = Duration.zero;
    _ticker.start();
    setState(() => phase = _Phase.playing);
  }

  void _onEvent(String e) {
    switch (e) {
      case 'jump':
        HapticFeedback.selectionClick();
      case 'heart':
        HapticFeedback.lightImpact();
      case 'bump':
        HapticFeedback.mediumImpact();
      case 'over':
        HapticFeedback.heavyImpact();
        WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    }
  }

  void _finish() {
    if (!mounted) return;
    _ticker.stop();
    final s = world!.score;
    _newBest = s > best;
    if (_newBest) scope.setSetting('hopBest', s);
    setState(() => phase = _Phase.over);
  }

  void _onTick(Duration elapsed) {
    final w = world;
    if (w == null) return;
    final dt = _last == Duration.zero ? 0.0 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    w.advance(dt.clamp(0, .05));
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final buddy = Buddy.from(scope.settings);
    final w = world;
    return Scaffold(
      backgroundColor: t.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Semantics(
              label: phase == _Phase.playing ? 'Game area. Tap to hop, hold to hop higher.' : null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: phase == _Phase.playing ? (_) => w?.press() : null,
                onTapUp: phase == _Phase.playing ? (_) => w?.release() : null,
                onTapCancel: phase == _Phase.playing ? () => w?.release() : null,
                child: CustomPaint(
                  painter: _HopPainter(world: w, image: _buddyImage, tone: t, reduced: Motion.reduced(context), repaint: _frame),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Space.sm),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back to Today',
                      style: IconButton.styleFrom(backgroundColor: t.card.withValues(alpha: .85), fixedSize: const Size(48, 48)),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    const Spacer(),
                    if (w != null)
                      ValueListenableBuilder<int>(
                        valueListenable: _frame,
                        builder: (_, _, _) => _Hud(world: w),
                      ),
                    const Spacer(),
                    IconButton(
                      tooltip: phase == _Phase.paused ? 'Resume' : 'Pause',
                      style: IconButton.styleFrom(backgroundColor: t.card.withValues(alpha: .85), fixedSize: const Size(48, 48)),
                      onPressed: phase == _Phase.playing
                          ? _pause
                          : phase == _Phase.paused
                          ? _resume
                          : null,
                      icon: Icon(phase == _Phase.paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (phase != _Phase.playing)
            Positioned.fill(
              child: ColoredBox(
                color: t.bg.withValues(alpha: phase == _Phase.ready ? .35 : .55),
                child: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(Space.xl),
                      child: switch (phase) {
                        _Phase.ready => _ReadyCard(
                          buddy: buddy,
                          best: best,
                          pace: pace ?? _defaultPace(),
                          onPace: (p) => setState(() => pace = p),
                          onStart: _start,
                        ),
                        _Phase.paused => _Card(
                          children: [
                            Semantics(header: true, child: Text('Paused', style: context.type.headlineMedium)),
                            const SizedBox(height: Space.lg),
                            FilledButton(onPressed: _resume, child: const Text('Keep playing')),
                            const SizedBox(height: Space.sm),
                            OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back to Today')),
                          ],
                        ),
                        _Phase.over => _OverCard(
                          buddy: buddy,
                          score: w?.score ?? 0,
                          hearts: w?.heartsTaken ?? 0,
                          best: math.max(best, w?.score ?? 0),
                          newBest: _newBest,
                          onAgain: _start,
                        ),
                        _Phase.playing => const SizedBox.shrink(),
                      },
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Hud extends StatelessWidget {
  final HopWorld world;
  const _Hud({required this.world});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Semantics(
      label: 'Score ${world.score}, ${world.lives} ${world.lives == 1 ? 'life' : 'lives'} left',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
        decoration: BoxDecoration(color: t.card.withValues(alpha: .85), borderRadius: BorderRadius.circular(Radii.pill)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < HopWorld.startLives; i++)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Icon(i < world.lives ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 18, color: t.period),
              ),
            const SizedBox(width: Space.sm),
            Text('${world.score}', style: context.type.titleMedium?.copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()])),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final List<Widget> children;
  const _Card({required this.children});
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 380),
    child: Panel(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  );
}

class _ReadyCard extends StatelessWidget {
  final Buddy buddy;
  final int best;
  final Pace pace;
  final ValueChanged<Pace> onPace;
  final VoidCallback onStart;
  const _ReadyCard({required this.buddy, required this.best, required this.pace, required this.onPace, required this.onStart});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return _Card(
      children: [
        Center(
          child: Hero(
            tag: buddyHeroTag,
            child: RoundBuddy(buddy: buddy, size: 104, ring: t.card),
          ),
        ),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text('Buddy Hop', style: context.type.headlineLarge, textAlign: TextAlign.center),
        ),
        const SizedBox(height: Space.xs),
        Text(
          'Help ${buddy.label} hop over pebbles, bushes and puddles. Tap anywhere to hop, hold to hop higher. Catch the hearts.',
          style: context.type.bodyMedium?.copyWith(color: t.inkSoft),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Space.lg),
        SegmentedButton<Pace>(
          segments: const [
            ButtonSegment(value: Pace.gentle, label: Text('Gentle'), icon: Icon(Icons.spa_outlined)),
            ButtonSegment(value: Pace.lively, label: Text('Lively'), icon: Icon(Icons.bolt_outlined)),
          ],
          selected: {pace},
          onSelectionChanged: (s) => onPace(s.first),
        ),
        if (best > 0) ...[const SizedBox(height: Space.md), Text('Best so far: $best', style: context.type.bodyMedium, textAlign: TextAlign.center)],
        const SizedBox(height: Space.lg),
        FilledButton(onPressed: onStart, child: const Text('Start')),
        const SizedBox(height: Space.sm),
        TextButton.icon(
          onPressed: () => openBreathe(context, buddy),
          icon: const Icon(Icons.air_rounded, size: 18),
          label: Text('Or breathe slowly with ${buddy.label}'),
        ),
      ],
    );
  }
}

class _OverCard extends StatelessWidget {
  final Buddy buddy;
  final int score, hearts, best;
  final bool newBest;
  final VoidCallback onAgain;
  const _OverCard({required this.buddy, required this.score, required this.hearts, required this.best, required this.newBest, required this.onAgain});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Semantics(
      liveRegion: true,
      child: _Card(
        children: [
          Center(
            child: Hero(
              tag: buddyHeroTag,
              child: RoundBuddy(buddy: buddy, size: 88, ring: t.card),
            ),
          ),
          const SizedBox(height: Space.md),
          Semantics(
            header: true,
            child: Text(newBest ? 'A new best!' : '${buddy.label} needs a little rest', style: context.type.headlineMedium, textAlign: TextAlign.center),
          ),
          const SizedBox(height: Space.sm),
          Text(
            '$score points · $hearts heart${hearts == 1 ? '' : 's'} caught${newBest ? '' : ' · best $best'}',
            style: context.type.titleMedium?.copyWith(color: t.inkSoft),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Space.sm),
          Text(
            hearts >= 5 ? 'All those hearts are yours to keep.' : 'Taking a break is self-care too.',
            style: context.type.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Space.lg),
          FilledButton(onPressed: onAgain, child: const Text('Play again')),
          const SizedBox(height: Space.sm),
          OutlinedButton.icon(
            onPressed: () => openBreathe(context, buddy),
            icon: const Icon(Icons.air_rounded, size: 18),
            label: Text('Breathe with ${buddy.label} for a minute'),
          ),
          const SizedBox(height: Space.sm),
          TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back to Today')),
        ],
      ),
    );
  }
}

/// Draws the scene: a soft sky, two layers of hills and clouds moving at
/// different speeds (parallax), the ground, obstacles, hearts and the buddy.
class _HopPainter extends CustomPainter {
  final HopWorld? world;
  final ui.Image? image;
  final Tone tone;
  final bool reduced;
  _HopPainter({required this.world, required this.image, required this.tone, required this.reduced, required Listenable repaint}) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final t = tone;
    final w = world;
    final dist = w?.distance ?? 0;
    final u = math.min(size.height * .115, size.width / 7.2);
    final ground = size.height * .64;
    Offset at(double x, double y) => Offset(x * u, ground - y * u);

    // Sky.
    final sky = t.dark ? [const Color(0xFF1E1830), const Color(0xFF3A2440)] : [const Color(0xFFFFE3EC), const Color(0xFFFFF6EE)];
    canvas.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, ground), sky));
    // Sun or moon.
    canvas.drawCircle(
      Offset(size.width * .8, size.height * .2),
      u * .9,
      Paint()..color = t.dark ? const Color(0xFFF3E6C8) : const Color(0xFFFFC9A8).withValues(alpha: .9),
    );

    // Clouds (slowest). Drawn opaque into one translucent layer so the
    // puffs merge instead of showing their overlaps.
    final cOff = reduced ? 0.0 : dist * .12 * u;
    canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: t.dark ? .1 : .88));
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
      final p = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width + 4; x += 6) {
        final s = (x + off) / u;
        p.lineTo(x, ground - base * u - amp * u * (math.sin(s * .45) * .6 + math.sin(s * .17 + 1) * .4));
      }
      p
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(p, Paint()..color = c);
    }

    hills(.25, 1.6, 1.0, t.dark ? const Color(0xFF3B2A4C) : const Color(0xFFF6CFE0));
    hills(.5, .7, .6, t.dark ? const Color(0xFF2F3A3A) : const Color(0xFFCDE8D2));

    // Ground with grass ticks.
    canvas.drawRect(
      Rect.fromLTRB(0, ground, size.width, size.height),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, ground),
          Offset(0, size.height),
          t.dark ? [const Color(0xFF243127), const Color(0xFF1A221D)] : [const Color(0xFFB7DDB8), const Color(0xFFE6F2E0)],
        ),
    );
    canvas.drawRect(Rect.fromLTRB(0, ground, size.width, ground + u * .12), Paint()..color = t.dark ? const Color(0xFF3E5A44) : const Color(0xFF8CC79A));
    final tick = Paint()
      ..color = (t.dark ? const Color(0xFF3E5A44) : const Color(0xFF9ACFA6))
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 40; i++) {
      final x = ((i * 1.37 - dist) % 14) / 14 * (size.width + u) - u * .5;
      final y = ground + u * (.4 + (i * 7 % 5) * .25);
      canvas.drawLine(Offset(x, y), Offset(x + u * .1, y - u * .18), tick);
    }

    if (w == null) {
      _buddy(canvas, at(HopWorld.buddyX, 0), u, 0, 0, 1);
      return;
    }

    for (final o in w.obstacles) {
      _obstacle(canvas, o, at(o.x, 0), u);
    }
    final bob = reduced ? 0.0 : math.sin(w.time * 4) * .08;
    for (final h in w.hearts) {
      if (!h.taken) _heart(canvas, at(h.x, h.y + bob), u * .62, t.periodVivid);
    }

    // Buddy and its shadow.
    final shadowScale = 1 - math.min(.6, w.y / 4);
    canvas.drawOval(
      Rect.fromCenter(center: at(HopWorld.buddyX, 0) + Offset(0, u * .06), width: u * .9 * shadowScale, height: u * .2 * shadowScale),
      Paint()..color = Colors.black.withValues(alpha: .16 * shadowScale),
    );
    final blinking = w.protectedFor > 0 && !w.over;
    final alpha = blinking ? (reduced ? .55 : ((w.protectedFor * 10).floor().isEven ? .35 : 1.0)) : 1.0;
    final tilt = (-w.vy * .025).clamp(-.35, .35);
    _buddy(canvas, at(HopWorld.buddyX, w.y), u, tilt, w.squash, alpha);
  }

  void _buddy(Canvas canvas, Offset feet, double u, double tilt, double squash, double alpha) {
    final r = HopPhysics.radius * u;
    final sx = 1 + squash * .14, sy = 1 - squash * .14;
    canvas.save();
    canvas.translate(feet.dx, feet.dy);
    canvas.scale(sx, sy);
    canvas.translate(0, -r);
    canvas.rotate(tilt);
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    canvas.saveLayer(rect.inflate(4), Paint()..color = Colors.white.withValues(alpha: alpha));
    canvas.drawCircle(Offset.zero, r + 3, Paint()..color = Colors.white);
    final img = image;
    if (img != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(rect));
      paintImage(canvas: canvas, rect: rect, image: img, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
      canvas.restore();
    } else {
      canvas.drawCircle(Offset.zero, r, Paint()..color = tone.period);
    }
    canvas.restore();
    canvas.restore();
  }

  void _obstacle(Canvas canvas, Obstacle o, Offset base, double u) {
    final w = o.width * u, h = o.height * u;
    switch (o.kind) {
      case ObstacleKind.pebbles:
        final stone = Paint()..color = tone.dark ? const Color(0xFF8E8696) : const Color(0xFFB9AFB7);
        final light = Paint()..color = tone.dark ? const Color(0xFFA9A1B0) : const Color(0xFFD6CED4);
        canvas.drawOval(Rect.fromLTWH(base.dx, base.dy - h * .7, w * .62, h * .7), stone);
        canvas.drawOval(Rect.fromLTWH(base.dx + w * .4, base.dy - h, w * .6, h), stone);
        canvas.drawOval(Rect.fromLTWH(base.dx + w * .52, base.dy - h * .9, w * .22, h * .3), light);
      case ObstacleKind.bush:
        final leaf = Paint()..color = tone.dark ? const Color(0xFF3F7A57) : const Color(0xFF5FAE7A);
        final c = base + Offset(w / 2, 0);
        canvas.drawCircle(c + Offset(-w * .25, -h * .38), w * .3, leaf);
        canvas.drawCircle(c + Offset(w * .25, -h * .38), w * .3, leaf);
        canvas.drawCircle(c + Offset(0, -h * .68), w * .34, leaf);
        final flower = Paint()..color = tone.periodVivid;
        for (final (fx, fy) in [(-.25, .5), (.18, .72), (.28, .35), (-.05, .9)]) {
          canvas.drawCircle(c + Offset(w * fx, -h * fy), u * .07, flower);
        }
      case ObstacleKind.puddle:
        final water = Paint()..color = tone.dark ? const Color(0xFF4F7FB0) : const Color(0xFF9CCBF0);
        canvas.drawOval(Rect.fromLTWH(base.dx, base.dy - u * .1, w, u * .24), water);
        canvas.drawOval(Rect.fromLTWH(base.dx + w * .2, base.dy - u * .06, w * .3, u * .07), Paint()..color = Colors.white.withValues(alpha: .7));
    }
  }

  void _heart(Canvas canvas, Offset c, double s, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy + s * .35)
      ..cubicTo(c.dx - s * .9, c.dy - s * .2, c.dx - s * .35, c.dy - s * .75, c.dx, c.dy - s * .3)
      ..cubicTo(c.dx + s * .35, c.dy - s * .75, c.dx + s * .9, c.dy - s * .2, c.dx, c.dy + s * .35)
      ..close();
    canvas.drawPath(p.shift(const Offset(0, 2)), Paint()..color = Colors.black.withValues(alpha: .12));
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawCircle(c + Offset(-s * .22, -s * .28), s * .08, Paint()..color = Colors.white.withValues(alpha: .8));
  }

  @override
  bool shouldRepaint(_HopPainter old) => old.world != world || old.image != image || old.tone.dark != tone.dark;
}
