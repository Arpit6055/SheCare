// Today: a greeting, the date and a two-week strip on the gradient canvas;
// then the hero card (a 270° cycle ring with a 3D illustration at its centre
// and a swooping timeline), the next-period estimate, one contextual action
// and one-tap logging. Recorded bleeding is solid magenta; anything estimated
// is a softer or dashed version of the same hue. Every quick tap saves with
// Undo.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../cycle_engine.dart';
import '../domain.dart';
import '../health.dart';
import '../insights.dart';
import '../modes.dart';
import '../period_actions.dart';
import '../period_flow.dart';
import '../care.dart';
import 'calendar_view.dart' show openCalendarAt;
import 'illustration.dart';
import '../game/buddy_hop_page.dart' show BuddyPeek;
import 'art.dart';
import 'recall.dart';
import 'scope.dart';
import 'sheets.dart';
import 'tokens.dart';

class TodayView extends StatelessWidget {
  final VoidCallback onOpenSettings;
  final VoidCallback? onOpenCalendar;
  const TodayView({super.key, required this.onOpenSettings, this.onOpenCalendar});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.state;
    final today = day(DateTime.now());
    final e = s.estimate;
    final fertileToday = scope.showFertility &&
        e != null &&
        !e.fertilitySuppressed &&
        s.current == null &&
        s.status != Status.late &&
        !today.isBefore(e.fertileStart) &&
        !today.isAfter(e.fertileEnd);
    final prompts = healthPrompts(scope.logs, scope.settings, DateTime.now());
    final header = <Widget>[
      _Greeting(onOpenSettings: onOpenSettings),
      const SizedBox(height: Space.lg),
      _DateRow(onOpenCalendar: onOpenCalendar),
      const SizedBox(height: Space.md),
    ];
    if (isPregnant(scope.settings)) return _PregnancyToday(prompts: prompts, header: header);

    final children = <Widget>[...header];
    if (s.status == Status.empty) {
      children.addAll([const _WeekStrip(), const SizedBox(height: Space.lg), const _EmptyHero()]);
    } else {
      children
        ..add(const _WeekStrip())
        ..add(const SizedBox(height: Space.lg))
        // The one thing people come to do (log a period starting or
        // ending) sits inside the hero, above the fold on a 360x640 phone.
        ..add(_Staggered(index: 0, child: CycleDial(state: s, showFertility: scope.showFertility, action: _HeroAction(state: s))))
        ..add(const SizedBox(height: Space.md))
        ..add(_PeriodPanel(state: s));
      if (CarePrefs.from(scope.settings).today) children.addAll([const SizedBox(height: Space.md), const _Staggered(index: 1, child: CareCard())]);
      children.addAll([const SizedBox(height: Space.md), _Staggered(index: 1, child: _NextPeriod(state: s))]);
      if (fertileToday) children.addAll([const SizedBox(height: Space.md), _FertileNote(fromTest: e.lhPositive != null)]);
      if (s.status == Status.late) children.addAll([const SizedBox(height: Space.md), _LateCard(state: s)]);
    }
    children.addAll([const SizedBox(height: Space.lg), const _Staggered(index: 2, child: QuickLog())]);
    if (prompts.isNotEmpty) children.addAll([const SizedBox(height: Space.md), _PromptLink(prompt: prompts.first)]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.lg + 4, Space.md, Space.lg + 4, navClearance),
      children: children,
    );
  }
}

/// Cards fade up one after another on first show (not under reduced motion).
class _Staggered extends StatelessWidget {
  final int index;
  final Widget child;
  const _Staggered({required this.index, required this.child});
  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index * 110),
      curve: Interval(index * .18, 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: c)),
      child: child,
    );
  }
}

/// A greeting with no name (nothing personal is stored), and the brand mark.
class _Greeting extends StatelessWidget {
  final VoidCallback onOpenSettings;
  const _Greeting({required this.onOpenSettings});
  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final part = h < 12 ? 'morning' : h < 17 ? 'afternoon' : 'evening';
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: 'Good ', style: TextStyle(color: context.tone.inkSoft)),
              TextSpan(text: part, style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            style: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w500, fontSize: 16),
          ),
        ),
        const BrandMark(size: 40),
      ],
    );
  }
}

class _DateRow extends StatelessWidget {
  final VoidCallback? onOpenCalendar;
  const _DateRow({required this.onOpenCalendar});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(DateFormat('d MMMM, y').format(DateTime.now()), style: context.type.headlineSmall),
          ),
        ),
        if (onOpenCalendar != null)
          IconButton(
            tooltip: 'Open calendar',
            onPressed: onOpenCalendar,
            style: IconButton.styleFrom(
              backgroundColor: t.card.withValues(alpha: t.dark ? .6 : .7),
              side: BorderSide(color: t.line),
              fixedSize: const Size(48, 48),
            ),
            icon: const Icon(Icons.calendar_today_outlined, size: 20),
          ),
      ],
    );
  }
}

enum _DayKind { plain, period, predicted, fertile }

/// Two weeks of day pills: this week and next. Recorded period days are solid
/// magenta; the estimated next-period window is hatched; estimated fertile
/// days are a lilac tint; today is solid black. Display only: the same facts
/// are on the cards below, which screen readers read.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.state;
    final e = s.estimate;
    final today = day(DateTime.now());
    final first = MaterialLocalizations.of(context).firstDayOfWeekIndex; // 0 = Sunday
    final offset = (today.weekday % 7 - first + 7) % 7;
    final start = today.subtract(Duration(days: offset));
    final days = [for (var i = 0; i < 14; i++) DateTime.utc(start.year, start.month, start.day + i)];
    final fertility = scope.showFertility && e != null && !e.fertilitySuppressed && s.status != Status.late && s.current == null;
    _DayKind kind(DateTime d) {
      if (!d.isAfter(today) && s.periods.any((p) => p.contains(d))) return _DayKind.period;
      if (e != null && s.current == null && d.isAfter(today) && !d.isBefore(e.earliest) && !d.isAfter(e.latest)) return _DayKind.predicted;
      if (fertility && d.isAfter(today.subtract(const Duration(days: 1))) && !d.isBefore(e.fertileStart) && !d.isAfter(e.fertileEnd)) {
        return _DayKind.fertile;
      }
      return _DayKind.plain;
    }

    final logged = scope.logFor(today) != null;
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.25,
        child: Column(
          children: [
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        DateFormat('E').format(days[i]),
                        style: context.type.labelMedium?.copyWith(color: context.tone.ink, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Space.sm),
            for (final row in [days.sublist(0, 7), days.sublist(7)])
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Row(
                  children: [
                    for (final d in row)
                      Expanded(
                        child: Center(child: _DayPill(date: d, kind: kind(d), today: d == today, logged: d == today && logged)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  final DateTime date;
  final _DayKind kind;
  final bool today, logged;
  const _DayPill({required this.date, required this.kind, required this.today, required this.logged});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    // Today is black, unless it is a recorded period day: then it keeps the
    // period colour and gets a black ring, so the run of period days is
    // unbroken.
    final todayPeriod = today && kind == _DayKind.period;
    final (Color fill, Color fg) = today && !todayPeriod
        ? (t.action, t.onAction)
        : switch (kind) {
            _DayKind.period => (t.period, t.onPeriod),
            _DayKind.predicted => (t.periodSoft, t.ink),
            _DayKind.fertile => (t.fertileSoft, t.ink),
            _DayKind.plain => (t.dark ? Colors.white.withValues(alpha: .07) : Colors.white.withValues(alpha: .62), t.ink),
          };
    return SizedBox.square(
      dimension: 42,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _PillPainter(
                fill,
                kind == _DayKind.predicted && !today ? t.predicted : null,
                t.dark ? null : t.line,
                ring: todayPeriod ? t.action : null,
              ),
              child: Center(
                child: Text(
                  '${date.day}',
                  style: TextStyle(fontFamily: sans, fontSize: 14, fontWeight: today ? FontWeight.w700 : FontWeight.w500, color: fg),
                ),
              ),
            ),
          ),
          if (logged)
            Positioned(
              right: -3,
              top: -3,
              child: Container(
                width: 17,
                height: 17,
                decoration: BoxDecoration(color: t.card, shape: BoxShape.circle, border: Border.all(color: t.action, width: 1.4)),
                child: Icon(Icons.check, size: 11, color: t.ink),
              ),
            ),
        ],
      ),
    );
  }
}

/// A day circle; [hatch] draws the diagonal stripes used for estimates.
class _PillPainter extends CustomPainter {
  final Color fill;
  final Color? hatch, edge, ring;
  _PillPainter(this.fill, this.hatch, this.edge, {this.ring});
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = fill);
    if (ring != null) {
      canvas.drawCircle(
        c,
        r - 1.25,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = ring!,
      );
    }
    if (hatch != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
      final p = Paint()
        ..color = hatch!.withValues(alpha: .35)
        ..strokeWidth = 1.4;
      for (var x = -size.width; x < size.width * 2; x += 6) {
        canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
      }
      canvas.restore();
      canvas.drawCircle(
        c,
        r - .8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = hatch!,
      );
    } else if (edge != null && fill.a < 1) {
      canvas.drawCircle(
        c,
        r - .5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = edge!.withValues(alpha: .7),
      );
    }
  }

  @override
  bool shouldRepaint(_PillPainter o) => o.fill != fill || o.hatch != hatch || o.edge != edge || o.ring != ring;
}

/// The hero card: cycle day, legend, a 270° segmented ring with a 3D
/// illustration at its centre, and a swooping timeline with a "Today" knob.
class CycleDial extends StatelessWidget {
  final CycleState state;
  final bool showFertility;
  final Widget? action;
  const CycleDial({super.key, required this.state, required this.showFertility, this.action});

  static Emoji emojiFor(CycleState s, bool fertileNow) {
    if (s.status == Status.onPeriod) return Emoji.dropOfBlood;
    if (s.status == Status.late) return Emoji.teacup;
    if (s.status == Status.noEstimate) return Emoji.lotus;
    if (s.status == Status.dueNow) return Emoji.hotBeverage;
    if (fertileNow) return Emoji.cherryBlossom;
    final e = s.estimate;
    if (e != null && day(DateTime.now()).isAfter(e.ovulation)) return Emoji.moon;
    return Emoji.seedling;
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final e = s.estimate;
    final t = context.tone;
    final latest = s.latest!;
    final cycleDay = s.cycleDay!;
    final onPeriod = s.status == Status.onPeriod;
    final fertility = showFertility && e != null && !e.fertilitySuppressed && s.status != Status.late;
    final today = day(DateTime.now());
    final fertileNow = fertility && s.current == null && !today.isBefore(e.fertileStart) && !today.isAfter(e.fertileEnd);
    final sem = [
      '${onPeriod ? 'Period' : 'Cycle'} day $cycleDay',
      if (e != null) 'next period estimated between ${shortDate(e.earliest)} and ${shortDate(e.latest)}',
    ].join(', ');
    int idx(DateTime d) => d.difference(latest.start).inDays + 1;
    final total = math.max(cycleDay, e == null ? defaultCycleLength : idx(e.latest));
    return Panel(
        padding: const EdgeInsets.fromLTRB(Space.lg + 4, Space.lg + 2, Space.lg + 4, Space.md),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: LayoutBuilder(
            builder: (context, box) {
              final ring = math.min(box.maxWidth - Space.lg, 260.0);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Semantics(
                          label: sem,
                          excludeSemantics: true,
                          child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(onPeriod ? 'PERIOD DAY' : 'CYCLE DAY', style: context.type.labelMedium?.copyWith(letterSpacing: 1)),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text('$cycleDay', style: context.type.displaySmall?.copyWith(fontSize: 40, color: onPeriod ? t.period : t.ink)),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    onPeriod
                                        ? 'started ${relDay(latest.start).toLowerCase() == 'today' ? 'today' : shortDate(latest.start)}'
                                        : e == null
                                        ? ''
                                        : 'of about ${e.cycleLength}',
                                    style: context.type.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        ),
                      ),
                    ],
                  ),
                  if (action != null) ...[const SizedBox(height: Space.md), action!],
                  const SizedBox(height: Space.sm),
                  ExcludeSemantics(child: Wrap(
                    spacing: Space.md,
                    runSpacing: Space.xs,
                    children: [
                      LegendDot(color: t.periodVivid, label: 'Period'),
                      if (e != null) LegendDot(color: t.periodVivid, label: 'Estimate', hollow: true),
                      if (fertility) LegendDot(color: t.fertileVivid, label: 'Fertile window (est.)', hollow: true),
                    ],
                  )),
                  const SizedBox(height: Space.md),
                  // The ring's open bottom quarter is where the timeline swoops
                  // through: lay the ring out a little shorter than it paints.
                  Align(
                    alignment: Alignment.topCenter,
                    heightFactor: .86,
                    child: SizedBox.square(
                      dimension: ring,
                      child: _RingSweep(
                        builder: (p) => Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _RingPainter(
                                  tone: t,
                                  total: total,
                                  cycleDay: cycleDay,
                                  lastBleed: latest.end == null ? cycleDay : idx(latest.end!),
                                  window: e == null ? null : (idx(e.earliest), idx(e.latest)),
                                  fertile: fertility ? (idx(e.fertileStart), idx(e.fertileEnd)) : null,
                                  progress: p,
                                ),
                              ),
                            ),
                            Transform.scale(
                              scale: .86 + .14 * p,
                              child: EmojiDisc(emojiFor(s, fertileNow), size: ring * .6, art: .74),
                            ),
                            // The comfort buddy sits on the rim of the centre
                            // circle, feet over the edge: tap it to play Buddy
                            // Hop. It flies from here into the game.
                            Positioned(
                              left: ring / 2 + ring * .3 * math.cos(.62) - BuddyPeek.width(ring * .2) / 2,
                              top: ring / 2 + ring * .3 * math.sin(.62) - (ring * .2) * BuddyFigure.heightRatio * .78,
                              child: BuddyPeek(size: ring * .2, rise: ((p - .55) / .45).clamp(0.0, 1.0)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ExcludeSemantics(child: _Swoop(
                    total: total,
                    cycleDay: cycleDay,
                    lastBleed: latest.end == null ? cycleDay : idx(latest.end!),
                    window: e == null ? null : (idx(e.earliest), idx(e.latest)),
                  )),
                ],
              );
            },
          ),
        ),
    );
  }
}

/// Runs the ring sweep once on first build (instant under reduced motion).
class _RingSweep extends StatelessWidget {
  final Widget Function(double progress) builder;
  const _RingSweep({required this.builder});
  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return builder(1);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.long,
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => builder(v),
    );
  }
}

enum _Seg { period, estimate, fertile, rest }

class _RingPainter extends CustomPainter {
  final Tone tone;
  final int total, cycleDay, lastBleed;
  final (int, int)? window, fertile;
  final double progress;
  _RingPainter({
    required this.tone,
    required this.total,
    required this.cycleDay,
    required this.lastBleed,
    required this.window,
    required this.fertile,
    required this.progress,
  });

  static const start = math.pi * .75; // 7:30, the gap sits at the bottom
  static const sweep = math.pi * 1.5; // 270°

  /// Band width as a share of the ring's diameter (thick, as in the
  /// reference: about a tenth).
  static const band = .105;

  @override
  void paint(Canvas canvas, Size size) {
    final t = tone;
    final c = size.center(Offset.zero);
    final w = size.width * band;
    final r = size.width / 2 - w / 2 - 4;
    final rect = Rect.fromCircle(center: c, radius: r);
    final per = sweep / total;
    final visible = sweep * progress;
    double ang(num dayIndex) => start + (dayIndex - 1) * per;

    // The ring is cut into segments (recorded bleeding, estimated fertile
    // window, estimated next period, and the rest of the cycle between them),
    // each with round caps and a clear gap, so the phases read at a glance.
    final kinds = List<_Seg>.filled(total + 1, _Seg.rest);
    if (fertile != null) {
      for (var d = math.max(1, fertile!.$1); d <= math.min(total, fertile!.$2); d++) {
        kinds[d] = _Seg.fertile;
      }
    }
    if (window != null) {
      for (var d = math.max(1, window!.$1); d <= math.min(total, window!.$2); d++) {
        kinds[d] = _Seg.estimate;
      }
    }
    for (var d = 1; d <= math.min(lastBleed, total); d++) {
      kinds[d] = _Seg.period;
    }
    final runs = <(_Seg, int, int)>[];
    for (var d = 1; d <= total; d++) {
      if (runs.isNotEmpty && runs.last.$1 == kinds[d] && runs.last.$3 == d - 1) {
        runs[runs.length - 1] = (kinds[d], runs.last.$2, d);
      } else {
        runs.add((kinds[d], d, d));
      }
    }

    // Round caps reach w/2 past each end; leave a visible gap beyond that.
    final cap = (w / 2) / r;
    final gap = (w * .28) / r;
    Color colour(_Seg k) => switch (k) {
      _Seg.period => t.periodVivid,
      _Seg.estimate => t.periodVivid.withValues(alpha: t.dark ? .62 : .42),
      _Seg.fertile => t.fertileVivid.withValues(alpha: t.dark ? .7 : .55),
      _Seg.rest => t.rest,
    };
    for (final (k, from, to) in runs) {
      var a0 = ang(from) + cap + gap / 2;
      var a1 = ang(to + 1) - cap - gap / 2;
      if (from == 1) a0 = ang(1) + cap;
      if (to == total) a1 = ang(total + 1) - cap;
      if (a1 < a0) {
        // Too short for its caps: a single round dot at its middle.
        final mid = (ang(from) + ang(to + 1)) / 2;
        a0 = a1 = mid;
      }
      if (a0 - start > visible) continue;
      final end = math.min(a1, start + visible);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w
        ..color = colour(k);
      if (end - a0 < 1e-3) {
        canvas.drawCircle(c + Offset(math.cos(a0), math.sin(a0)) * r, w / 2, p..style = PaintingStyle.fill);
      } else {
        canvas.drawArc(rect, a0, end - a0, false, p);
      }
      // Estimates are never solid: a dashed edge rides just outside them.
      if (k == _Seg.estimate || k == _Seg.fertile) {
        _dash(canvas, c, r + w * .5 + 4, a0 - cap * .6, end + cap * .6, k == _Seg.fertile ? t.fertileVivid : t.periodVivid, visible);
      }
    }

    // Dotted inner guide: one dot per day.
    final dotR = r - w * .5 - 9;
    for (var d = 1; d <= total; d++) {
      final a = ang(d) + per / 2;
      if (a - start > visible) break;
      final col = switch (kinds[d]) {
        _Seg.period => t.periodVivid,
        _Seg.estimate => t.predicted,
        _Seg.fertile => t.fertileVivid,
        _Seg.rest => t.inkSoft.withValues(alpha: t.dark ? .55 : .4),
      };
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * dotR, 1.5, Paint()..color = col);
    }

    // Today: a white knob with a ring in the colour of the segment under it.
    final ta = ang(cycleDay) + per / 2;
    if (ta - start <= visible + per) {
      final k = c + Offset(math.cos(ta), math.sin(ta)) * r;
      final under = kinds[cycleDay.clamp(1, total)];
      final edge = switch (under) {
        _Seg.period || _Seg.estimate => t.periodVivid,
        _Seg.fertile => t.fertileVivid,
        _Seg.rest => t.ink,
      };
      final kr = w * .62;
      canvas.drawCircle(k + const Offset(0, 2), kr + 2, Paint()
        ..color = Colors.black.withValues(alpha: t.dark ? .45 : .14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawCircle(k, kr, Paint()..color = t.dark ? Palette.nightInk : Colors.white);
      canvas.drawCircle(
        k,
        kr - 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..color = edge,
      );
    }
  }

  void _dash(Canvas canvas, Offset c, double radius, double a0, double a1, Color col, double visible) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = col.withValues(alpha: tone.dark ? .95 : .85);
    final step = 7 / radius, len = 3 / radius;
    for (var a = a0; a < a1 - len; a += step) {
      if (a - start > visible) break;
      canvas.drawArc(Rect.fromCircle(center: c, radius: radius), a, len, false, p);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.tone.brightness != tone.brightness ||
      o.total != total ||
      o.cycleDay != cycleDay ||
      o.lastBleed != lastBleed ||
      o.window != window ||
      o.fertile != fertile ||
      o.progress != progress;
}

/// The swooping timeline under the ring: the cycle laid along a curve, day
/// dots, the elapsed part in magenta, and a knob with a "Today" chip.
class _Swoop extends StatelessWidget {
  final int total, cycleDay, lastBleed;
  final (int, int)? window;
  const _Swoop({required this.total, required this.cycleDay, required this.lastBleed, required this.window});

  static Path curve(Size s) => Path()
    ..moveTo(-8, s.height * .22)
    ..cubicTo(s.width * .28, s.height * 1.02, s.width * .72, s.height * 1.02, s.width + 8, s.height * .22);

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, 74);
        final metric = curve(size).computeMetrics().first;
        final f = ((cycleDay - .5) / total).clamp(.04, .96);
        final pos = metric.getTangentForOffset(metric.length * f)!.position;
        const knob = 36.0;
        return SizedBox(
          height: size.height + 8,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _SwoopPainter(t, total, cycleDay, lastBleed, window)),
              ),
              Positioned(
                left: pos.dx - knob / 2,
                top: pos.dy - knob / 2,
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    color: t.period,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.card, width: 3),
                    boxShadow: [BoxShadow(color: t.period.withValues(alpha: t.dark ? .5 : .35), blurRadius: 12, offset: const Offset(0, 4))],
                  ),
                  child: Icon(Icons.trip_origin, size: 16, color: t.onPeriod),
                ),
              ),
              Positioned(
                left: (pos.dx + (f > .7 ? -knob / 2 - 70 : knob / 2 + 4)).clamp(0.0, size.width - 66),
                top: math.max(0, pos.dy - knob - 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: t.card,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: t.period, width: 1.2),
                  ),
                  child: Text('Today', style: context.type.labelMedium?.copyWith(color: t.ink, fontSize: 12)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SwoopPainter extends CustomPainter {
  final Tone t;
  final int total, cycleDay, lastBleed;
  final (int, int)? window;
  _SwoopPainter(this.t, this.total, this.cycleDay, this.lastBleed, this.window);
  @override
  void paint(Canvas canvas, Size size) {
    final s = Size(size.width, size.height - 8);
    final m = _Swoop.curve(s).computeMetrics().first;
    final f = ((cycleDay - .5) / total).clamp(.04, .96);
    Paint line(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = c;
    canvas.drawPath(m.extractPath(m.length * f, m.length), line(t.rest));
    canvas.drawPath(m.extractPath(0, m.length * f), line(t.periodVivid.withValues(alpha: .85)));
    for (var d = 1; d <= total; d += math.max(1, total ~/ 7)) {
      if ((d - cycleDay).abs() < total / 10) continue;
      final pos = m.getTangentForOffset(m.length * ((d - .5) / total).clamp(.02, .98))!.position;
      final inWindow = window != null && d >= window!.$1 && d <= window!.$2;
      final color = d <= lastBleed
          ? t.periodVivid
          : d < cycleDay
          ? t.periodVivid.withValues(alpha: .7)
          : inWindow
          ? t.predicted
          : t.rest;
      canvas.drawCircle(pos, 6, Paint()..color = t.card);
      canvas.drawCircle(pos, 4.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_SwoopPainter o) =>
      o.t.brightness != t.brightness || o.total != total || o.cycleDay != cycleDay || o.lastBleed != lastBleed || o.window != window;
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero();
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: ArtworkTile(Artwork.recall, size: 160)),
          const SizedBox(height: Space.lg),
          Text('Your cycle starts here', style: context.type.headlineLarge),
          const SizedBox(height: Space.sm),
          Text(
            'Add the periods you remember and SheCare will show your cycle day and an estimate of the next one. Even one helps.',
            style: context.type.bodyMedium?.copyWith(color: context.tone.inkSoft),
          ),
          const SizedBox(height: Space.xl),
          FilledButton(onPressed: () => openRecall(context), child: const Text('Add past periods')),
          const SizedBox(height: Space.sm),
          OutlinedButton(onPressed: () => startToday(context, scope), child: const Text('My period started today')),
        ],
      ),
    );
  }
}

Future<void> openRecall(BuildContext context) {
  final scope = AppScope.of(context);
  return Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => AppScope(
      logs: scope.logs,
      settings: scope.settings,
      vault: scope.vault,
      refresh: scope.refresh,
      lock: scope.lock,
      child: const RecallPage(),
    ),
  ));
}

/// One tap: a period starting today, with today's flow if one was logged.
Future<void> startToday(BuildContext context, AppScope scope) => startOn(context, scope, day(DateTime.now()));

/// Logs a period starting [d] (today or a recent day) in one tap, with Undo.
Future<void> startOn(BuildContext context, AppScope scope, DateTime d) async {
  final today = day(DateTime.now());
  final usual = usualPeriodDays(scope.state);
  final flow = scope.logFor(d)?.flow;
  try {
    final change = startWithUsualEnd(scope.logs, d, bleedingFlows.contains(flow) ? flow! : 'Medium', DateTime.now(), usual);
    HapticFeedback.mediumImpact();
    final when = d == today ? 'today' : relDay(d, today).toLowerCase() == 'yesterday' ? 'yesterday' : 'on ${shortDate(d)}';
    final end = usualEnd(d, usual);
    final tail = end.isBefore(today) ? '' : '. Pencilled in until ${shortDate(end)}';
    await scope.apply(context, change, message: change.summary ?? 'Period started $when$tail');
  } catch (e) {
    if (context.mounted) showPeriodError(context, e);
  }
}

/// Records the end of the latest period on [d], in one tap, with Undo.
Future<void> endOn(BuildContext context, AppScope scope, Period p, DateTime d) async {
  try {
    final change = p.ongoing ? endPeriod(scope.logs, d, DateTime.now()) : editPeriod(scope.logs, p, p.start, d, DateTime.now());
    HapticFeedback.mediumImpact();
    final n = d.difference(p.start).inDays + 1;
    await scope.apply(context, change, message: 'Period saved: ${shortDate(p.start)} – ${shortDate(d)}, $n day${n == 1 ? '' : 's'}');
  } catch (e) {
    if (context.mounted) showPeriodError(context, e);
  }
}

/// The hero's own button: "Log period" or "Period ended", one tap for today.
class _HeroAction extends StatelessWidget {
  final CycleState state;
  const _HeroAction({required this.state});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final current = state.current;
    final today = day(DateTime.now());
    final style = FilledButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
    );
    if (current != null) {
      return FilledButton.icon(
        style: style,
        onPressed: () => endOn(context, scope, current, today),
        icon: const Icon(Icons.check_rounded, size: 20),
        label: const Text('Period ended today'),
      );
    }
    return FilledButton.icon(
      style: style,
      onPressed: () => startOn(context, scope, today),
      icon: const Icon(Icons.water_drop_outlined, size: 20),
      label: const Text('Period started today'),
    );
  }
}

/// Under the hero: everything else about this period's dates, answered with
/// chips instead of dialogs. Asks about the end when it's due.
class _PeriodPanel extends StatelessWidget {
  final CycleState state;
  const _PeriodPanel({required this.state});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final t = context.tone;
    final today = day(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final usual = usualPeriodDays(state);
    final q = endQuestion(state, today, snoozedOn: scope.settings['endAskSnooze'] as String?);
    Widget chip(String label, VoidCallback onTap, {IconData? icon}) => ActionChip(
      avatar: icon == null ? null : Icon(icon, size: 18),
      label: Text(label),
      onPressed: onTap,
    );
    Widget chips(List<Widget> c) => Wrap(spacing: Space.sm, runSpacing: Space.sm, children: c);
    Widget calendarChip(DateTime focus) => chip('Pick on calendar', () => openCalendarAt(focus), icon: Icons.calendar_month_outlined);

    switch (q) {
      case OngoingEnd(:final period, :final suggested):
        return Panel(
          color: t.periodSoft,
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text('Has your period ended?', style: context.type.titleMedium)),
              const SizedBox(height: Space.xs),
              Text(
                'It started ${shortDate(period.start)}. Yours usually last about $usual days.',
                style: context.type.bodyMedium?.copyWith(color: t.ink),
              ),
              const SizedBox(height: Space.md),
              chips([
                FilledButton(onPressed: () => endOn(context, scope, period, suggested), child: Text('Yes, on ${shortDate(suggested)}')),
                if (yesterday.isAfter(suggested)) chip('Yesterday', () => endOn(context, scope, period, yesterday)),
                chip('Today', () => endOn(context, scope, period, today)),
                chip('Still going', () {
                  HapticFeedback.selectionClick();
                  scope.setSetting('endAskSnooze', dateKey(today));
                }),
                calendarChip(period.start),
              ]),
            ],
          ),
        );
      case MissingEnd(:final period, :final suggested):
        final n = suggested.difference(period.start).inDays + 1;
        return Panel(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text('When did your ${shortDate(period.start)} period end?', style: context.type.titleMedium)),
              const SizedBox(height: Space.xs),
              Text('Only its first day is saved. Adding the last day keeps your averages honest.',
                  style: context.type.bodyMedium?.copyWith(color: t.inkSoft)),
              const SizedBox(height: Space.md),
              chips([
                FilledButton(onPressed: () => endOn(context, scope, period, suggested), child: Text('${shortDate(suggested)} ($n days)')),
                calendarChip(period.start),
              ]),
            ],
          ),
        );
      case null:
        break;
    }
    final current = state.current;
    if (current != null) {
      final end = usualEnd(current.start, usual);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              end.isBefore(today)
                  ? 'Usually about $usual days for you.'
                  : 'Usually about $usual days, so likely until ${DateFormat('EEE, MMM d').format(end)}. It\'s pencilled in on the calendar.',
              style: context.type.bodyMedium?.copyWith(color: t.inkSoft),
            ),
            const SizedBox(height: Space.sm),
            chips([
              if (current.start.isBefore(today)) chip('Ended yesterday', () => endOn(context, scope, current, yesterday)),
              chip('Change dates', () => openCalendarAt(current.start), icon: Icons.edit_calendar_outlined),
            ]),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Started on another day?', style: context.type.bodyMedium?.copyWith(color: t.inkSoft)),
          const SizedBox(height: Space.sm),
          chips([
            chip('Yesterday', () => startOn(context, scope, yesterday)),
            chip('2 days ago', () => startOn(context, scope, today.subtract(const Duration(days: 2)))),
            calendarChip(today),
            chip('Add past periods', () => openRecall(context), icon: Icons.history),
          ]),
        ],
      ),
    );
  }
}

/// The caring note on Today: one kind message a day, chosen for where you
/// are in your cycle, with one of the owner's illustrations or your comfort
/// buddy beside it.
class CareCard extends StatefulWidget {
  const CareCard({super.key});
  @override
  State<CareCard> createState() => _CareCardState();
}

class _CareCardState extends State<CareCard> {
  /// Writes "shown today" once per message and day, even if the settings
  /// store doesn't echo it back (as in tests).
  static final _recorded = <String>{};

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final prefs = CarePrefs.from(scope.settings);
    final today = day(DateTime.now());
    final seen = careSeenFrom(scope.settings);
    final phase = carePhase(scope.state, today);
    final m = pickCare(CareLibrary.messages, phase, today, seen, playful: prefs.playful);
    if (m == null) return const SizedBox.shrink();
    final key = '${m.id}@${dateKey(today)}';
    if (seen[m.id] != dateKey(today) && _recorded.add(key)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        scope.setSetting('careSeen', careSeenAfter(seen, m.id, today));
      });
    }
    final art = Artwork.byId(m.art);
    final buddy = Buddy.from(scope.settings);
    final t = context.tone;
    return Semantics(
      container: true,
      label: 'A note for you. ${m.text}',
      excludeSemantics: true,
      child: Panel(
        color: phase == CarePhase.periodEarly || phase == CarePhase.periodLate ? t.periodSoft : null,
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            if (art != null) ArtworkTile(art, size: 88, decorative: true) else BuddyAvatar(buddy, size: 88),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(art == null ? 'A NOTE FROM ${buddy.label.toUpperCase()}' : 'A NOTE FOR YOU',
                      style: context.type.labelSmall?.copyWith(letterSpacing: .8, color: t.inkSoft)),
                  const SizedBox(height: Space.xs),
                  Text(m.text, style: context.type.titleMedium?.copyWith(height: 1.3)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextPeriod extends StatelessWidget {
  final CycleState state;
  const _NextPeriod({required this.state});
  @override
  Widget build(BuildContext context) {
    final e = state.estimate;
    String headline;
    String? detail;
    switch (state.status) {
      case Status.onPeriod:
        final usual = periodLength(state);
        headline = usual == null ? 'Take it gently today' : 'Periods usually last ${usual.typical} days for you';
        detail = e == null ? null : 'Next period estimated around ${shortDate(e.expected)}';
      case Status.between:
        final n = state.daysUntil!;
        headline = n == 1 ? 'Next period in about 1 day' : 'Next period in about $n days';
        detail = 'Could start ${shortDate(e!.earliest)} – ${shortDate(e.latest)}';
      case Status.dueNow:
        headline = 'Your period could start any day';
        detail = 'Estimated ${shortDate(e!.earliest)} – ${shortDate(e.latest)}';
      case Status.late:
        final n = state.daysLate!;
        headline = 'No new period logged yet';
        detail = 'The estimated window ended ${n == 1 ? 'yesterday' : '$n days ago'}.';
      case Status.noEstimate:
        headline = state.paused ? 'Estimates are paused' : 'No single date right now';
        detail = state.paused
            ? 'Your life situation can change bleeding patterns, so dates aren\'t estimated.'
            : 'Your recorded cycle lengths have varied a lot, so one date wouldn\'t be honest.';
      case Status.empty:
        headline = '';
    }
    return Semantics(
      button: true,
      onTapHint: 'how this estimate works',
      child: Panel(
        padding: const EdgeInsets.all(Space.lg + 4),
        onTap: () => openSheet<void>(context, const EstimateExplainer()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(headline, style: context.type.headlineSmall)),
                Icon(Icons.arrow_outward, size: 20, color: context.tone.inkSoft),
              ],
            ),
            if (detail != null) ...[
              const SizedBox(height: Space.xs),
              Text(detail, style: context.type.bodyMedium?.copyWith(color: context.tone.inkSoft)),
            ],
            const SizedBox(height: Space.md),
            EstimateTag(
              icon: Icons.info_outline,
              label: e == null
                  ? 'Why?'
                  : switch (e.basis) {
                      Basis.typical => 'Typical $defaultCycleLength-day cycle',
                      Basis.early => 'From ${e.usedCycles} cycle${e.usedCycles == 1 ? '' : 's'}',
                      Basis.personal => 'From your last ${e.usedCycles} cycles',
                    },
            ),
          ],
        ),
      ),
    );
  }
}

/// Late-period reassurance, with a warm cup rather than an alarm.
class _LateCard extends StatelessWidget {
  final CycleState state;
  const _LateCard({required this.state});
  @override
  Widget build(BuildContext context) => Panel(
    color: context.tone.tiles[2],
    padding: const EdgeInsets.all(Space.lg),
    onTap: () => openSheet<void>(context, const EstimateExplainer()),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const EmojiArt(Emoji.teacup, size: 56),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Late is common', style: context.type.titleMedium),
              const SizedBox(height: 2),
              Text(
                'Stress, illness, travel or sleep changes can all shift a period. If it has started, log it below. Tap for more.',
                style: context.type.bodyMedium?.copyWith(color: context.tone.inkSoft),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One-tap logging for today. Flow and your most-used symptoms save as you
/// tap (with Undo); "More" opens the full check-in with the same keys.
class QuickLog extends StatelessWidget {
  const QuickLog({super.key});

  static List<String> topSymptoms(List<DailyLog> logs, {int n = 6}) {
    final counts = <String, int>{};
    for (final l in logs) {
      for (final t in l.tags) {
        final c = canonicalTag(t);
        counts[c] = (counts[c] ?? 0) + 1;
      }
    }
    final ranked = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return [...ranked, ...symptomTags.where((t) => !ranked.contains(t))].take(n).toList();
  }

  Future<void> save(BuildContext context, AppScope scope, void Function(DailyLog) edit, String message) async {
    final today = day(DateTime.now());
    final found = scope.logFor(today);
    final l = found == null ? DailyLog(date: dateKey(today)) : DailyLog.fromJson(found.toJson());
    edit(l);
    HapticFeedback.selectionClick();
    final change = isEmptyDailyLog(l) ? Change(const [], found == null ? const [] : [l.date]) : Change([l]);
    await scope.apply(context, change, message: message);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final t = context.tone;
    final today = day(DateTime.now());
    final log = scope.logFor(today);
    final flow = log?.flow ?? 'None';
    final tags = (log?.tags ?? const <String>[]).map(canonicalTag).toSet();
    final inPeriod = scope.state.periods.any((p) => p.contains(today));
    final top = topSymptoms(scope.logs);
    return Panel(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Semantics(header: true, child: Text('Today\'s log', style: context.type.headlineSmall))),
              if (log != null) Icon(Icons.check_circle, size: 20, color: t.fertile),
            ],
          ),
          const SizedBox(height: 2),
          Text('Tap to save. Undo is always one tap away.', style: context.type.bodySmall),
          const SizedBox(height: Space.md),
          Text('Bleeding', style: context.type.titleSmall),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final f in const ['None', 'Spotting', 'Light', 'Medium', 'Heavy'])
                ChoiceChip(
                  label: Text(f),
                  selected: log != null && flow == f,
                  onSelected: (_) async {
                    await save(context, scope, (l) => l.flow = f, f == 'None' ? 'No bleeding today' : '$f flow saved');
                    if (!context.mounted) return;
                    if (bleedingFlows.contains(f) && !inPeriod && !isPregnant(scope.settings)) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                          content: Text('$f flow saved. Is this a new period?'),
                          duration: const Duration(seconds: 8),
                          persist: false,
                          action: SnackBarAction(label: 'Start period', onPressed: () => startToday(context, AppScope.of(context))),
                        ));
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: Space.md),
          Text('How you feel', style: context.type.titleSmall),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final tag in top)
                FilterChip(
                  label: Text(tag),
                  selected: tags.contains(tag),
                  onSelected: (v) => save(
                    context,
                    scope,
                    (l) => v ? (l.tags.any((x) => canonicalTag(x) == tag) ? null : l.tags.add(tag)) : l.tags.removeWhere((x) => canonicalTag(x) == tag),
                    v ? '$tag logged' : '$tag removed',
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Space.sm)),
              onPressed: () => openSheet<bool>(context, CheckInSheet(date: today)),
              icon: const Icon(Icons.add_circle_outline, size: 20),
              label: const Text('Mood, energy, pain and notes'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PregnancyToday extends StatelessWidget {
  final List<HealthPrompt> prompts;
  final List<Widget> header;
  const _PregnancyToday({required this.prompts, required this.header});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final preg = pregnancyInfo(scope.settings, DateTime.now());
    final checkedIn = scope.logFor(day(DateTime.now())) != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.lg + 4, Space.md, Space.lg + 4, navClearance),
      children: [
        ...header,
        const Center(child: EmojiDisc(Emoji.pinkHeart, size: 140)),
        const SizedBox(height: Space.lg),
        Text(preg == null ? 'PREGNANCY MODE' : 'PREGNANCY · WEEK', style: context.type.labelMedium),
        if (preg != null) ...[
          Semantics(
            label: 'Pregnancy week ${preg.weeks}, day ${preg.daysIntoWeek}',
            excludeSemantics: true,
            child: Text('${preg.weeks}', style: context.type.displayLarge),
          ),
          const SizedBox(height: Space.lg),
          Text(
            preg.pastMaxTracked
                ? '43+ weeks · Update or end pregnancy mode in Life situation'
                : 'Week ${preg.weeks}, day ${preg.daysIntoWeek} · Estimated due date ${shortDate(preg.dueDate)}',
            style: context.type.headlineMedium,
          ),
          const SizedBox(height: Space.xs),
          Text(
            'Period and fertility predictions are paused. Temperature and ovulation-test loggers are hidden.',
            style: context.type.bodyLarge?.copyWith(color: context.tone.inkSoft),
          ),
        ] else ...[
          const SizedBox(height: Space.md),
          Text('Estimates are paused', style: context.type.headlineLarge),
          const SizedBox(height: Space.xs),
          Text(
            'Add your last period or due date to see gestational weeks, or log how you feel today.',
            style: context.type.bodyLarge?.copyWith(color: context.tone.inkSoft),
          ),
        ],
        const SizedBox(height: Space.xl),
        FilledButton(
          onPressed: () => openSheet<bool>(context, CheckInSheet(date: day(DateTime.now()))),
          child: Text(checkedIn ? 'Checked in today · edit' : 'Daily check-in'),
        ),
        const SizedBox(height: Space.sm),
        if (preg == null)
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined),
            onPressed: () async {
              final next = await runPregnancySetup(context, scope.settings, scope.logs);
              if (next == null) return;
              await saveSettingsKeys(scope.vault, next);
              await scope.refresh();
            },
            label: const Text('Add due date or last period'),
          ),
        TextButton.icon(
          icon: const Icon(Icons.tune, size: 18),
          onPressed: () async {
            final next = await runPregnancyExit(context, scope.settings);
            if (next == null) return;
            await saveSettingsKeys(scope.vault, next);
            await scope.refresh();
          },
          label: const Text('End or update pregnancy mode'),
        ),
        if (prompts.isNotEmpty) ...[
          const SizedBox(height: Space.xl),
          _PromptLink(prompt: prompts.first),
        ],
      ],
    );
  }
}

class _FertileNote extends StatelessWidget {
  final bool fromTest;
  const _FertileNote({required this.fromTest});
  @override
  Widget build(BuildContext context) => Panel(
    color: context.tone.fertileSoft,
    padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
    onTap: () => openSheet<void>(context, const EstimateExplainer()),
    child: Row(
      children: [
        Icon(Icons.spa_outlined, color: context.tone.fertile, size: 20),
        const SizedBox(width: Space.md),
        Expanded(
          child: Text(
            fromTest
                ? 'Today is in your estimated fertile window, based on your positive ovulation test. A test suggests ovulation is near but can\'t confirm it.'
                : 'Today is in your estimated fertile window. Calendar estimate only, not confirmed ovulation.',
            style: context.type.bodyMedium,
          ),
        ),
      ],
    ),
  );
}

class _PromptLink extends StatelessWidget {
  final HealthPrompt prompt;
  const _PromptLink({required this.prompt});
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(Space.lg),
    onTap: () => openSheet<void>(context, PromptSheet(prompt: prompt)),
    child: Row(
      children: [
        Icon(Icons.chat_bubble_outline, color: context.tone.inkSoft, size: 20),
        const SizedBox(width: Space.md),
        Expanded(child: Text('A note about your recent logs', style: context.type.bodyMedium)),
        Icon(Icons.chevron_right, color: context.tone.inkSoft),
      ],
    ),
  );
}

class PromptSheet extends StatelessWidget {
  final HealthPrompt prompt;
  const PromptSheet({super.key, required this.prompt});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return SheetFrame(
      title: 'About your recent logs',
      content: [
        Text(prompt.message, style: context.type.bodyLarge),
        const SizedBox(height: Space.md),
        Text('This is a general prompt based on what you logged, not a diagnosis.', style: context.type.bodySmall),
      ],
      action: OutlinedButton(
        onPressed: () async {
          final ids = List<String>.from(scope.settings['dismissedAlerts'] as List? ?? [])..add(prompt.id);
          final nav = Navigator.of(context);
          await scope.setSetting('dismissedAlerts', ids);
          nav.pop();
        },
        child: const Text('Got it, hide this'),
      ),
    );
  }
}

/// In-context explanation of how estimates work and what they are not.
class EstimateExplainer extends StatelessWidget {
  const EstimateExplainer({super.key});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.state;
    final e = s.estimate;
    final used = s.used;
    final record = trackRecord(s);
    final usual = periodLength(s);
    final para = <String>[
      if (s.status == Status.late) lateGuidance(s),
      if (e == null && s.paused)
        scope.settings['context'] == contraceptionContext
            ? contraceptionPauseReason(scope.settings)
            : 'Estimates are paused because of the life situation chosen in Settings (for example pregnancy or postpartum). Bleeding in these situations often doesn\'t follow a cycle.',
      if (e == null && !s.paused && s.status != Status.empty)
        'Your recent cycle lengths range from ${used.map((c) => c.length).reduce((a, b) => a < b ? a : b)} to ${used.map((c) => c.length).reduce((a, b) => a > b ? a : b)} days. When they spread more than $withholdSpread days apart, no single date is shown.',
      if (e != null && e.basis == Basis.typical)
        'You haven\'t logged two period starts yet, so this uses a typical $defaultCycleLength-day cycle with a wide range (±$noHistoryHalfWidth days). It becomes personal as you log.',
      if (e != null && e.basis == Basis.personal)
        'Your next period is estimated from the middle value (median) of your last ${e.usedCycles} cycle lengths: ${e.cycleLength} days. The range reflects how much those cycles varied.',
      if (e != null && e.basis == Basis.early)
        'With ${e.usedCycles == 1 ? 'one cycle' : 'two cycles'} logged, your ${e.usedCycles == 1 ? 'cycle length' : 'middle cycle length'} (${e.recentMedian} days) is pulled a little toward the typical ${populationMeanCycle.toStringAsFixed(1)} days, giving ${e.cycleLength} days. In real cycle data this made early estimates more accurate. The range is wider until there are 3 cycles.',
      if (e != null && e.spread == Spread.varied || e?.spread == Spread.veryVaried)
        'Your recorded cycle lengths have varied by ${e!.longest! - e.shortest!} days, so the range is wider.',
      if (record != null)
        'How accurate this has been for you: with this method, ${record.insideRange} of your last ${record.checked} periods started inside the range shown, and ${record.withinTwoDays} within 2 days of the middle date. The typical miss was ${record.typicalMiss == 1 ? '1 day' : '${record.typicalMiss} days'}${record.largestMiss > record.typicalMiss ? ', the largest ${record.largestMiss} days' : ''}.',
      if (usual != null)
        'Your periods usually last ${usual.typical} days, the middle value of your last ${usual.count}${usual.shortest == usual.longest ? '' : ' (from ${usual.shortest} to ${usual.longest} days)'}.',
      if (scope.showFertility && e != null && e.fertilitySuppressed)
        'Because your estimated cycle length is under 20 days, ovulation and fertile-window estimates are hidden for this cycle.',
      if (scope.showFertility && e != null && !e.fertilitySuppressed && e.lhPositive != null)
        'You logged a positive ovulation test on ${shortDate(e.lhPositive!)}. Ovulation usually follows within about a day and a half, so it is estimated for ${shortDate(e.ovulation)}, and the fertile window is the 5 days before that plus the day itself. A test suggests ovulation is near; it can\'t confirm it.',
      if (scope.showFertility && e != null && !e.fertilitySuppressed && e.lhPositive == null && e.lutealCycles > 0)
        'Ovulation is estimated as ${e.lutealDays} days before the expected period. That is your own pattern: the middle value from ${e.lutealCycles} cycles where you logged a positive ovulation test. It is still an estimate and can\'t confirm ovulation. The fertile window shown is the 5 days before that estimate plus the day itself, widened by the uncertainty above.',
      if (scope.showFertility && (e == null || (!e.fertilitySuppressed && e.lhPositive == null && e.lutealCycles == 0)))
        'Ovulation is estimated as $defaultLutealDays days before the expected period. This is a calendar assumption: it can\'t detect or confirm ovulation, and your own pattern may differ. Logging ovulation (LH) test results in the daily check-in lets SheCare learn yours. The fertile window shown is the 5 days before that estimate plus the day itself, widened by the uncertainty above.',
      'Cycles that look implausible (under $minUsableCycle or over $maxUsableCycle days, often a missed log) and cycles you exclude stay in your history but aren\'t used.',
    ];
    return SheetFrame(
      title: 'How estimates work',
      content: [
        const Center(child: ArtworkTile(Artwork.body, size: 140)),
        const SizedBox(height: Space.lg),
        for (final p in para) ...[Text(p, style: context.type.bodyLarge), const SizedBox(height: Space.md)],
        Panel(
          padding: const EdgeInsets.all(Space.lg),
          child: Text(
            'Estimates are for information only. They are not a method of contraception, can\'t confirm ovulation or pregnancy, and aren\'t a medical diagnosis. If something about your cycle worries you, talk to a doctor.',
            style: context.type.bodyMedium,
          ),
        ),
      ],
    );
  }
}
