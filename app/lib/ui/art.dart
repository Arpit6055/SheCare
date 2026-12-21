// Original spot illustrations, drawn in code (zero assets, zero packages).
// One visual language: soft filled shapes in the palette's tints, a single
// 2.2 px ink-soft line weight, a clay accent used sparingly. They appear only
// at emotional anchors (welcome, empty states, recall, late, privacy) and
// never in dense data views. Purely decorative: excluded from semantics.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';

enum Art { welcome, emptyCycle, recall, calm, privacy, growth }

class Illustration extends StatelessWidget {
  final Art art;
  final double size;
  const Illustration(this.art, {super.key, this.size = 160});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _ArtPainter(art, context.tone)),
      ),
    ),
  );
}

class _ArtPainter extends CustomPainter {
  final Art art;
  final Tone t;
  _ArtPainter(this.art, this.t);

  late Size s;
  Offset p(double x, double y) => Offset(x * s.width, y * s.height);
  double u(double v) => v * s.width;

  Paint fill(Color c, [double a = 1]) => Paint()..color = c.withValues(alpha: a);
  Paint stroke([Color? c, double w = 2.2]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * s.width / 160
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = c ?? t.inkSoft.withValues(alpha: .85);

  void blob(Canvas c, Offset center, double r, Color color, [double a = 1, double wobble = .08, int seed = 3]) {
    final path = Path();
    const n = 9;
    for (var i = 0; i <= n; i++) {
      final ang = i / n * 2 * math.pi;
      final rr = r * (1 + wobble * math.sin(ang * seed + seed));
      final pt = center + Offset(math.cos(ang) * rr, math.sin(ang) * rr);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        final prevAng = (i - .5) / n * 2 * math.pi;
        final cr = r * (1 + wobble * math.cos(prevAng * seed));
        path.quadraticBezierTo(center.dx + math.cos(prevAng) * cr * 1.04, center.dy + math.sin(prevAng) * cr * 1.04, pt.dx, pt.dy);
      }
    }
    c.drawPath(path..close(), fill(color, a));
  }

  @override
  void paint(Canvas c, Size size) {
    s = size;
    switch (art) {
      case Art.welcome:
        _welcome(c);
      case Art.emptyCycle:
        _empty(c);
      case Art.recall:
        _recall(c);
      case Art.calm:
        _calm(c);
      case Art.privacy:
        _privacy(c);
      case Art.growth:
        _growth(c);
    }
  }

  /// A cycle ring of 28 beads with a crescent and a sprig: the whole app in
  /// one mark.
  void _welcome(Canvas c) {
    blob(c, p(.5, .52), u(.42), t.glows[0], t.dark ? .9 : 1, .06, 4);
    blob(c, p(.3, .7), u(.2), t.fertileSoft, .95, .1, 2);
    final center = p(.5, .5), r = u(.33);
    for (var i = 0; i < 28; i++) {
      final a = -math.pi / 2 + i / 28 * 2 * math.pi;
      final pt = center + Offset(math.cos(a) * r, math.sin(a) * r);
      final isPeriod = i < 5, isFertile = i >= 10 && i <= 15;
      c.drawCircle(
        pt,
        u(isPeriod ? .028 : .02),
        isPeriod ? fill(t.period) : isFertile ? fill(t.fertile, .8) : fill(t.inkSoft, .35),
      );
    }
    // Crescent.
    final moon = Path()..addOval(Rect.fromCircle(center: center, radius: u(.17)));
    final bite = Path()..addOval(Rect.fromCircle(center: center + Offset(u(.07), -u(.04)), radius: u(.15)));
    c.drawPath(Path.combine(PathOperation.difference, moon, bite), fill(t.plum, t.dark ? .9 : .85));
    // Sprig.
    final stem = Path()
      ..moveTo(p(.62, .9).dx, p(.62, .9).dy)
      ..quadraticBezierTo(p(.7, .78).dx, p(.7, .78).dy, p(.8, .72).dx, p(.8, .72).dy);
    c.drawPath(stem, stroke(t.fertile));
    for (final (x, y, a) in [(.68, .8, -.6), (.75, .74, -.2), (.71, .86, .5)]) {
      c.save();
      c.translate(p(x, y).dx, p(x, y).dy);
      c.rotate(a);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: u(.09), height: u(.045)), fill(t.fertile, .75));
      c.restore();
    }
  }

  /// An open ring waiting for its first bead: nothing logged yet.
  void _empty(Canvas c) {
    blob(c, p(.5, .52), u(.4), t.glows[0], t.dark ? .8 : 1, .07, 5);
    final center = p(.5, .5), r = u(.3);
    final ring = stroke(t.inkSoft.withValues(alpha: .55), 2.2);
    const dashes = 22;
    for (var i = 0; i < dashes; i++) {
      final a0 = -math.pi / 2 + i / dashes * 2 * math.pi;
      c.drawArc(Rect.fromCircle(center: center, radius: r), a0 + .05, 2 * math.pi / dashes * .45, false, ring);
    }
    // One clay drop at the top: "start here".
    final top = center + Offset(0, -r);
    final drop = Path()
      ..moveTo(top.dx, top.dy - u(.1))
      ..quadraticBezierTo(top.dx + u(.075), top.dy, top.dx, top.dy + u(.05))
      ..quadraticBezierTo(top.dx - u(.075), top.dy, top.dx, top.dy - u(.1));
    c.drawPath(drop, fill(t.period));
    c.drawCircle(center, u(.1), fill(t.fertileSoft));
    c.drawCircle(center, u(.1), stroke(t.fertile.withValues(alpha: .6), 1.6));
    c.drawLine(center + Offset(-u(.035), 0), center + Offset(u(.035), 0), stroke(t.fertile, 2.2));
    c.drawLine(center + Offset(0, -u(.035)), center + Offset(0, u(.035)), stroke(t.fertile, 2.2));
  }

  /// Three stacked month cards, the top one with a clay run of days.
  void _recall(Canvas c) {
    blob(c, p(.5, .55), u(.42), t.glows[2], t.dark ? .9 : 1, .07, 3);
    final r = Radius.circular(u(.06));
    for (var i = 2; i >= 0; i--) {
      final rect = Rect.fromLTWH(u(.2 + i * .05), u(.24 - i * .06), u(.56), u(.5));
      c.drawRRect(RRect.fromRectAndRadius(rect, r), fill(i == 0 ? t.card : t.raised, i == 0 ? 1 : .9));
      c.drawRRect(RRect.fromRectAndRadius(rect, r), stroke(t.inkSoft.withValues(alpha: i == 0 ? .6 : .3), 1.6));
    }
    final top = Rect.fromLTWH(u(.2), u(.24), u(.56), u(.5));
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 6; col++) {
        final ctr = Offset(top.left + u(.07) + col * u(.085), top.top + u(.12) + row * u(.095));
        final period = row == 1 && col >= 1 && col <= 4;
        final est = row == 3 && col >= 2 && col <= 4;
        if (period) {
          c.drawCircle(ctr, u(.032), fill(t.period));
        } else if (est) {
          c.drawCircle(ctr, u(.03), fill(t.periodSoft));
          c.drawCircle(ctr, u(.03), stroke(t.predicted, 1.2));
        } else {
          c.drawCircle(ctr, u(.012), fill(t.inkSoft, .35));
        }
      }
    }
  }

  /// A low sun on a calm horizon: reassurance when a period is late.
  void _calm(Canvas c) {
    blob(c, p(.5, .5), u(.42), t.glows[0], t.dark ? .8 : 1, .05, 2);
    final horizon = u(.62);
    c.save();
    c.clipRect(Rect.fromLTWH(0, 0, s.width, horizon));
    c.drawCircle(p(.5, .66), u(.2), fill(t.periodSoft));
    c.drawCircle(p(.5, .66), u(.2), stroke(t.predicted.withValues(alpha: .7), 1.8));
    c.restore();
    for (var i = 0; i < 3; i++) {
      final y = horizon + u(.07) * i;
      final path = Path()..moveTo(u(.18 + i * .06), y);
      for (var x = .18 + i * .06; x < .82 - i * .06; x += .08) {
        path.quadraticBezierTo(u(x + .02), y - u(.02), u(x + .04), y);
        path.quadraticBezierTo(u(x + .06), y + u(.02), u(x + .08), y);
      }
      c.drawPath(path, stroke(i == 0 ? t.inkSoft.withValues(alpha: .7) : t.fertile.withValues(alpha: .6 - i * .15)));
    }
  }

  /// A rounded shield with a keyhole inside soft rings: your space, closed.
  void _privacy(Canvas c) {
    final center = p(.5, .5);
    final ringColor = t.dark ? Palette.plumNight : Palette.plumSoft;
    for (var i = 3; i >= 1; i--) {
      c.drawCircle(center, u(.14 + i * .09), fill(ringColor, .10 + (3 - i) * .06));
    }
    final w = u(.34), h = u(.4);
    final top = center.dy - h / 2;
    final shield = Path()
      ..moveTo(center.dx, top)
      ..quadraticBezierTo(center.dx + w * .35, top + h * .08, center.dx + w / 2, top + h * .1)
      ..lineTo(center.dx + w / 2, top + h * .45)
      ..quadraticBezierTo(center.dx + w / 2, top + h * .85, center.dx, top + h)
      ..quadraticBezierTo(center.dx - w / 2, top + h * .85, center.dx - w / 2, top + h * .45)
      ..lineTo(center.dx - w / 2, top + h * .1)
      ..quadraticBezierTo(center.dx - w * .35, top + h * .08, center.dx, top)
      ..close();
    c.drawPath(shield, fill(t.dark ? Palette.nightCard : Palette.card));
    c.drawPath(shield, stroke((t.dark ? Palette.plumNight : Palette.plum).withValues(alpha: .8), 2));
    final k = center + Offset(0, -u(.02));
    c.drawCircle(k, u(.04), fill(t.period));
    final slot = Path()
      ..moveTo(k.dx - u(.018), k.dy + u(.02))
      ..lineTo(k.dx + u(.018), k.dy + u(.02))
      ..lineTo(k.dx + u(.01), k.dy + u(.1))
      ..lineTo(k.dx - u(.01), k.dy + u(.1))
      ..close();
    c.drawPath(slot, fill(t.period));
  }

  /// Bars that grow, the last ones still dashed: patterns arrive with time.
  void _growth(Canvas c) {
    blob(c, p(.5, .55), u(.4), t.glows[1], t.dark ? .9 : 1, .07, 4);
    final base = u(.74);
    final heights = [.18, .26, .22, .32, .28];
    for (var i = 0; i < heights.length; i++) {
      final x = u(.22 + i * .12);
      final rect = RRect.fromRectAndRadius(Rect.fromLTWH(x, base - u(heights[i]), u(.08), u(heights[i])), Radius.circular(u(.04)));
      if (i < 3) {
        c.drawRRect(rect, fill(i == 2 ? t.period : t.periodSoft));
      } else {
        c.drawRRect(rect, stroke(t.predicted.withValues(alpha: .6), 1.4));
      }
    }
    c.drawLine(Offset(u(.16), base + u(.02)), Offset(u(.84), base + u(.02)), stroke(t.inkSoft.withValues(alpha: .5), 1.6));
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.art != art || old.t.brightness != t.brightness;
}
