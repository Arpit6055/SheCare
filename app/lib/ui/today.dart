// Today: a cycle dial you can read at a glance (recorded bleeding solid,
// estimates soft and dashed), one contextual action, and one-tap logging for
// flow and your most-used symptoms. Every quick tap saves with Undo.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../cycle_engine.dart';
import '../domain.dart';
import '../health.dart';
import '../insights.dart';
import '../modes.dart';
import '../period_actions.dart';
import 'art.dart';
import 'recall.dart';
import 'scope.dart';
import 'sheets.dart';
import 'tokens.dart';

class TodayView extends StatelessWidget {
  final VoidCallback onOpenSettings;
  const TodayView({super.key, required this.onOpenSettings});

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
    if (isPregnant(scope.settings)) return _PregnancyToday(prompts: prompts);

    final children = <Widget>[];
    if (s.status == Status.empty) {
      children.add(const _EmptyHero());
    } else {
      children
        ..add(Center(child: CycleDial(state: s, showFertility: scope.showFertility)))
        ..add(const SizedBox(height: Space.lg))
        ..add(_NextPeriod(state: s));
      if (fertileToday) children.addAll([const SizedBox(height: Space.md), _FertileNote(fromTest: e.lhPositive != null)]);
      if (s.status == Status.late) children.addAll([const SizedBox(height: Space.md), _LateCard(state: s)]);
      children.addAll([const SizedBox(height: Space.lg), _PrimaryAction(state: s)]);
    }
    children.addAll([const SizedBox(height: Space.xl), const QuickLog()]);
    if (prompts.isNotEmpty) children.addAll([const SizedBox(height: Space.lg), _PromptLink(prompt: prompts.first)]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.xl, Space.xxl),
      children: children,
    );
  }
}

/// The hero: a ring for the current cycle. Recorded period days are solid
/// clay; the window the next period could start in is a soft dashed arc;
/// estimated fertile days are a sage tint; today is a dot with a halo.
class CycleDial extends StatelessWidget {
  final CycleState state;
  final bool showFertility;
  const CycleDial({super.key, required this.state, required this.showFertility});

  @override
  Widget build(BuildContext context) {
    final s = state;
    final e = s.estimate;
    final latest = s.latest!;
    final cycleDay = s.cycleDay!;
    final onPeriod = s.status == Status.onPeriod;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final width = MediaQuery.sizeOf(context).width;
    final size = math.min(width - Space.xl * 2, scale > 1.5 ? 300.0 : 260.0);
    final label = onPeriod ? 'PERIOD DAY' : 'CYCLE DAY';
    final sem = [
      '${onPeriod ? 'Period' : 'Cycle'} day $cycleDay',
      if (e != null) 'next period estimated between ${shortDate(e.earliest)} and ${shortDate(e.latest)}',
    ].join(', ');
    return Semantics(
      label: sem,
      excludeSemantics: true,
      // The ring is a fixed-size graphic: text inside it grows to 1.3x so it
      // never collides with the ring. The same facts are in the cards below,
      // which follow the full text size.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _DialPainter(
                    tone: context.tone,
                    start: latest.start,
                    periodEnd: latest.end,
                    cycleDay: cycleDay,
                    estimate: e,
                    fertility: showFertility && e != null && !e.fertilitySuppressed,
                    late: s.status == Status.late,
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(size * .16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: context.type.labelMedium),
                    Text('$cycleDay', style: context.type.displayLarge?.copyWith(color: onPeriod ? context.tone.period : null)),
                    if (e != null && !onPeriod)
                      Text('of about ${e.cycleLength}', style: context.type.bodySmall)
                    else if (onPeriod)
                      Text('started ${relDay(latest.start).toLowerCase() == 'today' ? 'today' : shortDate(latest.start)}', style: context.type.bodySmall),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  final Tone tone;
  final DateTime start;
  final DateTime? periodEnd;
  final int cycleDay;
  final Estimate? estimate;
  final bool fertility, late;
  _DialPainter({
    required this.tone,
    required this.start,
    required this.periodEnd,
    required this.cycleDay,
    required this.estimate,
    required this.fertility,
    required this.late,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final t = tone;
    final e = estimate;
    final center = size.center(Offset.zero);
    final stroke = size.width * .075;
    final r = size.width / 2 - stroke;
    int idx(DateTime d) => d.difference(start).inDays + 1; // cycle day of d
    final total = math.max(cycleDay, e == null ? 29 : idx(e.latest));
    final per = 2 * math.pi / total;
    double ang(num dayIndex) => -math.pi / 2 + (dayIndex - 1) * per;
    final rect = Rect.fromCircle(center: center, radius: r);
    // Soft inner disc.
    canvas.drawCircle(center, r - stroke * .9, Paint()..color = t.card.withValues(alpha: t.dark ? .55 : .75));
    // Track.
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = t.raised.withValues(alpha: t.dark ? .9 : 1),
    );
    void arc(num from, num to, Paint p) {
      if (to < from) return;
      canvas.drawArc(rect, ang(from) + per * .08, (to - from + 1) * per - per * .16, false, p);
    }

    Paint band(Color c, [double w = 1]) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke * w
      ..color = c;
    // Fertile window (estimate): sage tint.
    if (fertility && e != null && !late) {
      arc(idx(e.fertileStart).clamp(1, total), idx(e.fertileEnd).clamp(1, total), band(t.fertileSoft.withValues(alpha: t.dark ? 1 : .95)));
      final ov = idx(e.ovulation);
      if (ov >= 1 && ov <= total) {
        final p = center + Offset(math.cos(ang(ov) + per / 2), math.sin(ang(ov) + per / 2)) * r;
        canvas.drawCircle(p, stroke * .32, Paint()..color = t.fertile);
      }
    }
    // Estimated window for the next start: soft, dashed, never solid.
    if (e != null) {
      final a = idx(e.earliest), b = idx(e.latest);
      arc(a, b, band(t.periodSoft, .9));
      final dash = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = t.predicted;
      for (var d = a; d <= b; d++) {
        canvas.drawArc(Rect.fromCircle(center: center, radius: r + stroke * .62), ang(d) + per * .2, per * .6, false, dash);
        canvas.drawArc(Rect.fromCircle(center: center, radius: r - stroke * .62), ang(d) + per * .2, per * .6, false, dash);
      }
    }
    // Recorded bleeding: solid clay.
    final lastBleed = periodEnd == null ? cycleDay : idx(periodEnd!);
    arc(1, math.min(lastBleed, total), band(t.period));
    // Today.
    final now = center + Offset(math.cos(ang(cycleDay) + per / 2), math.sin(ang(cycleDay) + per / 2)) * r;
    canvas.drawCircle(now, stroke * .95, Paint()..color = t.ink.withValues(alpha: .12));
    canvas.drawCircle(now, stroke * .62, Paint()..color = t.bg);
    canvas.drawCircle(now, stroke * .42, Paint()..color = t.ink);
  }

  @override
  bool shouldRepaint(_DialPainter o) =>
      o.tone.brightness != tone.brightness ||
      o.start != start ||
      o.periodEnd != periodEnd ||
      o.cycleDay != cycleDay ||
      o.estimate != estimate ||
      o.fertility != fertility ||
      o.late != late;
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero();
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: Illustration(Art.emptyCycle, size: 168)),
        const SizedBox(height: Space.lg),
        Text('Your cycle starts here', style: context.type.headlineLarge, textAlign: TextAlign.center),
        const SizedBox(height: Space.sm),
        Text(
          'Add the periods you remember and SheCare will show your cycle day and an estimate of the next one. Even one helps.',
          style: context.type.bodyLarge?.copyWith(color: context.tone.inkSoft),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Space.xl),
        FilledButton.icon(
          icon: const Icon(Icons.history),
          onPressed: () => openRecall(context),
          label: const Text('Add past periods'),
        ),
        const SizedBox(height: Space.sm),
        OutlinedButton.icon(
          icon: const Icon(Icons.water_drop_outlined),
          onPressed: () => startToday(context, scope),
          label: const Text('My period started today'),
        ),
      ],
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
Future<void> startToday(BuildContext context, AppScope scope) async {
  final today = day(DateTime.now());
  final flow = scope.logFor(today)?.flow;
  try {
    final change = startPeriod(scope.logs, today, bleedingFlows.contains(flow) ? flow! : 'Medium', DateTime.now());
    HapticFeedback.mediumImpact();
    await scope.apply(context, change, message: change.summary ?? 'Period started today');
  } catch (e) {
    if (context.mounted) showPeriodError(context, e);
  }
}

class _PrimaryAction extends StatelessWidget {
  final CycleState state;
  const _PrimaryAction({required this.state});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final current = state.current;
    if (current != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            icon: const Icon(Icons.check),
            onPressed: () async {
              try {
                final change = endPeriod(scope.logs, DateTime.now(), DateTime.now());
                HapticFeedback.mediumImpact();
                await scope.apply(context, change, message: 'Period ended today');
              } catch (e) {
                if (context.mounted) showPeriodError(context, e);
              }
            },
            label: const Text('Period ended today'),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(onPressed: () => openSheet<bool>(context, const EndPeriodSheet()), child: const Text('Ended earlier?')),
              TextButton(onPressed: () => openSheet<void>(context, EditPeriodSheet(period: current)), child: const Text('Change start date')),
            ],
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          icon: const Icon(Icons.water_drop_outlined),
          onPressed: () => startToday(context, scope),
          label: const Text('Period started today'),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(onPressed: () => openSheet<bool>(context, const StartPeriodSheet()), child: const Text('Started another day?')),
            TextButton(onPressed: () => openRecall(context), child: const Text('Add past periods')),
          ],
        ),
      ],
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
        padding: const EdgeInsets.all(Space.lg),
        onTap: () => openSheet<void>(context, const EstimateExplainer()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(headline, style: context.type.headlineMedium),
            if (detail != null) ...[
              const SizedBox(height: Space.xs),
              Text(detail, style: context.type.bodyLarge?.copyWith(color: context.tone.inkSoft)),
            ],
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const _Key(solid: true, label: 'Recorded'),
                if (e != null) const _Key(solid: false, label: 'Estimate'),
                if (e != null)
                  EstimateTag(
                    icon: Icons.info_outline,
                    label: switch (e.basis) {
                      Basis.typical => 'Typical $defaultCycleLength-day cycle',
                      Basis.early => 'From ${e.usedCycles} cycle${e.usedCycles == 1 ? '' : 's'}',
                      Basis.personal => 'From your last ${e.usedCycles} cycles',
                    },
                  )
                else
                  const EstimateTag(icon: Icons.info_outline, label: 'Why?'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tiny legend swatch: solid for recorded, dashed for estimated.
class _Key extends StatelessWidget {
  final bool solid;
  final String label;
  const _Key({required this.solid, required this.label});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 10,
          decoration: BoxDecoration(
            color: solid ? t.period : t.periodSoft,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: solid ? null : Border.all(color: t.predicted, width: 1.2),
          ),
        ),
        const SizedBox(width: Space.xs),
        Text(label, style: context.type.bodySmall),
      ],
    );
  }
}

class _LateCard extends StatelessWidget {
  final CycleState state;
  const _LateCard({required this.state});
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(Space.lg),
    onTap: () => openSheet<void>(context, const EstimateExplainer()),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Illustration(Art.calm, size: 72),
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
  const _PregnancyToday({required this.prompts});
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final preg = pregnancyInfo(scope.settings, DateTime.now());
    final checkedIn = scope.logFor(day(DateTime.now())) != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.xl, Space.xl),
      children: [
        const SizedBox(height: Space.xl),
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
        FilledButton.icon(
          icon: Icon(checkedIn ? Icons.task_alt : Icons.add),
          onPressed: () => openSheet<bool>(context, CheckInSheet(date: day(DateTime.now()))),
          label: Text(checkedIn ? 'Checked in today · edit' : 'Daily check-in'),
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
