// Breathe with your buddy: one minute of slow breathing, 6 breaths a minute
// with a longer breath out (4 s in, 6 s out). In a lab study with healthy
// volunteers (Jafari et al., Pain 2020), this pattern lowered rated heat-pain
// intensity more than other breathing patterns. Lab evidence only: it is
// offered as a calm pause, never as treatment.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/illustration.dart';
import '../ui/tokens.dart';

const breatheIn = Duration(seconds: 4), breatheOut = Duration(seconds: 6);
const breatheRounds = 6;

Future<void> openBreathe(BuildContext context, Buddy buddy) =>
    Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => BreathePage(buddy: buddy)));

class BreathePage extends StatefulWidget {
  final Buddy buddy;
  const BreathePage({super.key, required this.buddy});
  @override
  State<BreathePage> createState() => _BreathePageState();
}

class _BreathePageState extends State<BreathePage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: breatheIn + breatheOut);
  int round = 0;
  bool inhaling = true, done = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        if (++round >= breatheRounds) {
          setState(() => done = true);
          HapticFeedback.mediumImpact();
        } else {
          _c.forward(from: 0);
        }
      }
    });
    _c.addListener(() {
      final nowIn = _c.value < breatheIn.inMilliseconds / (breatheIn + breatheOut).inMilliseconds;
      if (nowIn != inhaling) {
        HapticFeedback.selectionClick();
        setState(() => inhaling = nowIn);
      }
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// 0.72 at rest, 1.0 at the top of the breath in.
  double get scale {
    final split = breatheIn.inMilliseconds / (breatheIn + breatheOut).inMilliseconds;
    final v = _c.value;
    final k = v < split ? Curves.easeInOut.transform(v / split) : 1 - Curves.easeInOut.transform((v - split) / (1 - split));
    return .72 + .28 * k;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final visual = AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        // A soft glow with no edge breathes behind the buddy, and the buddy
        // itself fills up and lets go with you.
        final k = (scale - .72) / .28;
        return SizedBox(
          width: 260,
          height: 260,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 260 * scale,
                height: 260 * scale,
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [t.periodSoft, t.periodSoft.withValues(alpha: .55), t.periodSoft.withValues(alpha: 0)],
                    stops: const [0, .55, 1],
                  ),
                ),
              ),
              Positioned(
                bottom: 38,
                child: Container(
                  width: 100,
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    gradient: RadialGradient(colors: [Colors.black.withValues(alpha: .12 - .04 * k), Colors.black.withValues(alpha: 0)]),
                  ),
                ),
              ),
              Positioned(bottom: 42, child: BuddyFigure(widget.buddy, size: 150, stretch: k)),
            ],
          ),
        );
      },
    );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            done
                ? 'Nicely done.'
                : inhaling
                ? 'Breathe in…'
                : 'And slowly out…',
            style: context.type.headlineMedium,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(
          done ? 'One slow minute with ${widget.buddy.label}. Come back any time.' : 'Breath ${round + 1} of $breatheRounds · in for 4, out for 6',
          style: context.type.bodyMedium?.copyWith(color: t.inkSoft),
          textAlign: TextAlign.center,
        ),
        if (done) ...[
          const SizedBox(height: Space.xl),
          FilledButton(
            onPressed: () => setState(() {
              round = 0;
              done = false;
              _c.forward(from: 0);
            }),
            child: const Text('Another minute'),
          ),
          const SizedBox(height: Space.sm),
          OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Done')),
        ],
      ],
    );
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        systemOverlayStyle: t.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        leading: const CloseButton(),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            // Sideways (opened from the game): the buddy beside the words.
            final wide = box.maxWidth > box.maxHeight && box.maxWidth > 520;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.xl),
                child: wide
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(child: visual),
                          const SizedBox(width: Space.xl),
                          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: words),
                        ],
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [visual, const SizedBox(height: Space.xl), words]),
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}
