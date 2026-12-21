// Calendar: recorded vs estimated at a glance, and the selected day's details
// right underneath so planning and editing happen in one place.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../cycle_engine.dart';
import '../domain.dart';
import '../modes.dart';
import '../period_actions.dart';
import '../period_flow.dart';
import 'scope.dart';
import 'sheets.dart';
import 'tokens.dart';

/// Lets any screen open the calendar on a given day ("Change dates",
/// "Pick on calendar", Insights' "Edit dates"). The shell switches to the
/// calendar tab and the calendar jumps to that month with the day selected,
/// its actions ready underneath.
class CalendarRequest extends ChangeNotifier {
  DateTime? target;
  void go(DateTime d) {
    target = day(d);
    notifyListeners();
  }
}

final calendarRequest = CalendarRequest();
void openCalendarAt(DateTime d) => calendarRequest.go(d);

class CalendarView extends StatefulWidget {
  const CalendarView({super.key});
  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  DateTime month = DateTime.utc(DateTime.now().year, DateTime.now().month);
  DateTime selected = day(DateTime.now());

  /// While pressing and dragging across days: the period days as they will
  /// be once the finger lifts, the day the drag started on, and whether the
  /// drag marks days (it started on an unmarked day) or clears them.
  Set<DateTime>? painting;
  Set<DateTime> _paintBase = const {};
  DateTime? _anchor, _last;
  bool _adding = true;

  @override
  void initState() {
    super.initState();
    calendarRequest.addListener(_onRequest);
  }

  @override
  void dispose() {
    calendarRequest.removeListener(_onRequest);
    super.dispose();
  }

  void _onRequest() {
    final d = calendarRequest.target;
    if (d == null || !mounted) return;
    setState(() {
      month = DateTime.utc(d.year, d.month);
      selected = d;
    });
  }

  void shift(int months) => setState(() => month = DateTime.utc(month.year, month.month + months));

  DateTime? _dateAt(Offset local, double width, int lead, int days) {
    if (local.dx < 0 || local.dy < 0 || local.dx >= width) return null;
    final col = (local.dx / (width / 7)).floor().clamp(0, 6);
    final row = (local.dy / _cellHeight).floor();
    final i = row * 7 + col - lead;
    if (i < 0 || i >= days) return null;
    return DateTime.utc(month.year, month.month, i + 1);
  }

  void _paintStart(AppScope scope, DateTime? d) {
    final today = day(DateTime.now());
    if (d == null || d.isAfter(today) || isPregnant(scope.settings)) return;
    HapticFeedback.mediumImpact();
    _paintBase = periodDays(scope.logs, today);
    _adding = !_paintBase.contains(d);
    _anchor = d;
    _last = d;
    setState(() => painting = _apply(d));
  }

  void _paintMove(DateTime? d) {
    if (_anchor == null || d == null || d == _last) return;
    _last = d;
    HapticFeedback.selectionClick();
    setState(() => painting = _apply(d));
  }

  Set<DateTime> _apply(DateTime to) {
    final today = day(DateTime.now());
    final a = _anchor!;
    final lo = a.isBefore(to) ? a : to, hi = a.isBefore(to) ? to : a;
    final range = <DateTime>{
      for (var d = lo; !d.isAfter(hi) && !d.isAfter(today); d = d.add(const Duration(days: 1))) d,
    };
    return _adding ? {..._paintBase, ...range} : _paintBase.difference(range);
  }

  Future<void> _paintEnd(AppScope scope) async {
    final marked = painting;
    _anchor = null;
    _last = null;
    if (marked == null) return;
    try {
      final change = applyPeriodDays(scope.logs, marked, DateTime.now());
      if (change.save.isNotEmpty || change.delete.isNotEmpty) {
        HapticFeedback.mediumImpact();
        await scope.apply(context, change, message: change.summary);
      }
    } catch (e) {
      if (mounted) showPeriodError(context, e);
    } finally {
      if (mounted) setState(() => painting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final model = CalendarModel(scope.state, scope.logs, DateTime.now(), showFertility: scope.showFertility);
    final first = DateTime.utc(month.year, month.month);
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    final lead = weekLead(context, first);
    final isThisMonth = month.year == DateTime.now().year && month.month == DateTime.now().month;
    final today = day(DateTime.now());
    final canEdit = !isPregnant(scope.settings);
    final periods = scope.state.periods;
    final current = scope.state.current;
    final usual = usualPeriodDays(scope.state);
    final pencilEnd = current == null ? null : usualEnd(current.start, usual);
    final paint = painting;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, navClearance),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg - 2, 0, Space.xs, 0),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  liveRegion: true,
                  // Large headings grow less than body text, as Android 14's non-linear
                  // font scaling does (28 sp reaches about 1.4x at a 200% setting).
                  // This keeps "December" from breaking mid-word on small phones.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.4,
                    child: Text(DateFormat.yMMMM().format(month), style: context.type.headlineLarge),
                  ),
                ),
              ),
              IconButton(tooltip: 'Previous month', onPressed: () => shift(-1), icon: const Icon(Icons.chevron_left)),
              IconButton(tooltip: 'Next month', onPressed: () => shift(1), icon: const Icon(Icons.chevron_right)),
            ],
          ),
        ),
        if (!isThisMonth)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg - 2),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ActionChip(
                avatar: const Icon(Icons.today, size: 18),
                label: const Text('Today'),
                onPressed: () => setState(() {
                  month = DateTime.utc(DateTime.now().year, DateTime.now().month);
                  selected = today;
                }),
              ),
            ),
          ),
        const SizedBox(height: Space.md),
        Panel(
          padding: const EdgeInsets.fromLTRB(1, Space.lg, 1, Space.lg),
          child: Column(
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    for (final d in weekHeaders(context))
                      Expanded(
                        child: Center(child: Text(d, style: context.type.labelSmall)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Space.xs),
              // Day digits live in fixed 48 dp circles: cap their growth at 1.3x so
              // two-digit days stay inside. Each cell's semantics label carries the
              // full date at the reader's own size.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: LayoutBuilder(
                  builder: (context, box) => GestureDetector(
                    // Press and hold a day, then drag: marks (or, starting on a
                    // period day, clears) every day the finger crosses. Saved
                    // when the finger lifts, with Undo. The day actions below
                    // do the same one day at a time, for screen readers too.
                    onLongPressStart: canEdit ? (d) => _paintStart(scope, _dateAt(d.localPosition, box.maxWidth, lead, days)) : null,
                    onLongPressMoveUpdate: canEdit ? (d) => _paintMove(_dateAt(d.localPosition, box.maxWidth, lead, days)) : null,
                    onLongPressEnd: canEdit ? (_) => _paintEnd(scope) : null,
                    onLongPressCancel: canEdit ? () => setState(() => painting = null) : null,
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisExtent: _cellHeight),
                      itemCount: lead + days,
                      itemBuilder: (context, i) {
                        if (i < lead) return const SizedBox.shrink();
                        final date = DateTime.utc(month.year, month.month, i - lead + 1);
                        var info = model.info(date);
                        if (paint != null && !date.isAfter(today)) {
                          final on = paint.contains(date);
                          if (on && info.kind != DayKind.period) info = DayInfo(DayKind.period, logged: info.logged);
                          if (!on && info.kind == DayKind.period) info = DayInfo(DayKind.none, logged: info.logged);
                        }
                        final pencilled = paint == null && pencilEnd != null && date.isAfter(today) && !date.isAfter(pencilEnd);
                        return _DayCell(
                          date: date,
                          info: info,
                          position: info.kind == DayKind.period && paint == null ? positionIn(periods, date) : null,
                          usual: usual,
                          pencilled: pencilled,
                          selected: date == selected,
                          today: date == today,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => selected = date);
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              _Legend(fertility: scope.showFertility && !(scope.state.estimate?.fertilitySuppressed ?? false)),
              if (canEdit) ...[
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: Row(
                    children: [
                      Icon(Icons.touch_app_outlined, size: 18, color: context.tone.inkSoft),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          'Tap a day to start or end a period there. Press and hold, then drag, to mark several days at once.',
                          style: context.type.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          child: _DayDetail(date: selected, info: model.info(selected), pencilled: pencilEnd != null && selected.isAfter(today) && !selected.isAfter(pencilEnd)),
        ),
      ],
    );
  }
}

const double _cellHeight = 52;

String kindLabel(DayKind k) => switch (k) {
  DayKind.period => 'Period, recorded',
  DayKind.spotting => 'Spotting, recorded',
  DayKind.predicted => 'Period could start, estimated',
  DayKind.fertile => 'Fertile window, estimated',
  DayKind.ovulation => 'Ovulation, estimated',
  DayKind.none => '',
};

class _DayCell extends StatelessWidget {
  final DateTime date;
  final DayInfo info;
  final bool selected, today, pencilled;
  final ({int dayNo, int? of})? position;
  final int usual;
  final VoidCallback onTap;
  const _DayCell({
    required this.date,
    required this.info,
    required this.selected,
    required this.today,
    required this.onTap,
    this.position,
    this.usual = 5,
    this.pencilled = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    Color? fill;
    Color text = t.ink;
    BoxBorder? border;
    switch (info.kind) {
      case DayKind.period:
        fill = t.period;
        text = t.onPeriod;
      case DayKind.predicted:
        fill = t.periodSoft.withValues(alpha: .55);
        border = _DashedBorder(color: t.predicted);
      case DayKind.fertile:
        fill = t.fertileSoft;
      case DayKind.ovulation:
        fill = t.fertileSoft;
        border = Border.all(color: t.fertile, width: 2);
      case DayKind.spotting:
      case DayKind.none:
        break;
    }
    if (pencilled) {
      // The rest of a period in progress, pencilled in from the usual length.
      fill = t.periodSoft;
      border = _DashedBorder(color: t.period);
    }
    final pos = position;
    final label = [
      DateFormat.MMMMEEEEd().format(date),
      if (today) 'today',
      if (pos != null)
        pos.of == null ? 'Period, day ${pos.dayNo}, usually about $usual days' : 'Period, day ${pos.dayNo} of ${pos.of}'
      else if (pencilled)
        'Period likely continues, estimate'
      else if (kindLabel(info.kind).isNotEmpty)
        kindLabel(info.kind),
      if (info.logged && info.kind != DayKind.spotting) 'check-in logged',
    ].join(', ');
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: selected ? Border.all(color: t.ink, width: 2) : null,
          ),
          padding: const EdgeInsets.all(2),
          child: Container(
            decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: border),
            child: Stack(
              alignment: Alignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${date.day}',
                    style: TextStyle(
                      fontSize: 16,
                      color: text,
                      fontWeight: today ? FontWeight.w800 : FontWeight.w500,
                      decoration: today ? TextDecoration.underline : null,
                      decorationColor: text,
                      decorationThickness: 2,
                    ),
                  ),
                ),
                if (info.kind == DayKind.spotting)
                  Positioned(bottom: 5, child: _Dot(color: t.period, hollow: true))
                else if (info.logged)
                  Positioned(bottom: 5, child: _Dot(color: info.kind == DayKind.period ? text : t.inkSoft)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final bool hollow;
  const _Dot({required this.color, this.hollow = false});
  @override
  Widget build(BuildContext context) => Container(
    width: 6,
    height: 6,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: hollow ? null : color,
      border: hollow ? Border.all(color: color, width: 1.5) : null,
    ),
  );
}

/// Dashed circular border for estimated period days.
class _DashedBorder extends BoxBorder {
  final Color color;
  const _DashedBorder({required this.color});
  @override
  BorderSide get top => BorderSide(color: color);
  @override
  BorderSide get bottom => BorderSide(color: color);
  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.all(2);
  @override
  bool get isUniform => true;
  @override
  ShapeBorder scale(double t) => this;
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection, BoxShape shape = BoxShape.rectangle, BorderRadius? borderRadius}) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final r = rect.deflate(1);
    const dashes = 16;
    const sweep = 2 * 3.14159265 / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(r, i * sweep, sweep * .55, false, paint);
    }
  }
}

class _Legend extends StatelessWidget {
  final bool fertility;
  const _Legend({required this.fertility});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    Widget item(Widget swatch, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: Space.sm),
        Flexible(
          child: Text(text, style: context.type.bodySmall?.copyWith(color: t.ink)),
        ),
      ],
    );
    Widget circle({Color? fill, BoxBorder? border}) => Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: border),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: Wrap(
        spacing: Space.lg,
        runSpacing: Space.sm,
        children: [
          item(circle(fill: t.period), 'Period'),
          item(
            circle(
              fill: t.periodSoft.withValues(alpha: .55),
              border: _DashedBorder(color: t.predicted),
            ),
            'Could start (estimate)',
          ),
          if (fertility) ...[
            item(circle(fill: t.fertileSoft), 'Fertile (estimate)'),
            item(
              circle(
                fill: t.fertileSoft,
                border: Border.all(color: t.fertile, width: 2),
              ),
              'Ovulation (estimate)',
            ),
          ],
          item(
            SizedBox(
              width: 18,
              child: Center(child: _Dot(color: t.period, hollow: true)),
            ),
            'Spotting',
          ),
          item(
            SizedBox(
              width: 18,
              child: Center(child: _Dot(color: t.inkSoft)),
            ),
            'Check-in',
          ),
        ],
      ),
    );
  }
}

class _DayDetail extends StatelessWidget {
  final DateTime date;
  final DayInfo info;
  final bool pencilled;
  const _DayDetail({required this.date, required this.info, this.pencilled = false});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final t = context.tone;
    final log = scope.logFor(date);
    final today = day(DateTime.now());
    final future = date.isAfter(today);
    final periods = scope.state.periods;
    Period? period;
    for (final p in periods) {
      if (p.contains(date)) period = p;
    }
    final usual = usualPeriodDays(scope.state);
    final canEdit = !isPregnant(scope.settings);
    final before = period == null && !future ? periodEndingShortlyBefore(periods, date) : null;
    final summary = <String>[
      if (log != null && log.flow != 'None') '${log.flow} ${log.flow == 'Spotting' ? '' : 'flow'}'.trim(),
      ...?log?.tags,
      if (log?.measures['energy'] != null) 'Energy: ${energyLevels[(log!.measures['energy'] as num).round()] ?? log.measures['energy']}',
    ];

    Future<void> run(Change Function() make, String message) async {
      try {
        final change = make();
        HapticFeedback.mediumImpact();
        await scope.apply(context, change, message: change.summary ?? message);
      } catch (e) {
        if (context.mounted) showPeriodError(context, e);
      }
    }

    final now = DateTime.now();
    final p = period;
    String range(DateTime s, DateTime e) {
      final n = e.difference(s).inDays + 1;
      return '${shortDate(s)} – ${shortDate(e)}, $n day${n == 1 ? '' : 's'}';
    }

    final actions = <Widget>[
      if (canEdit && !future && p != null) ...[
        if (date != p.start)
          OutlinedButton.icon(
            icon: const Icon(Icons.first_page, size: 18),
            onPressed: () => run(() => editPeriod(scope.logs, p, date, p.end, now), p.end == null ? 'Start moved to ${shortDate(date)}' : 'Period now ${range(date, p.end!)}'),
            label: const Text('Start here'),
          ),
        if (p.ongoing || date != p.end || p.endInferred)
          OutlinedButton.icon(
            icon: const Icon(Icons.last_page, size: 18),
            onPressed: () => run(
              () => p.ongoing ? endPeriod(scope.logs, date, now) : editPeriod(scope.logs, p, p.start, date, now),
              'Period now ${range(p.start, date)}',
            ),
            label: Text(p.endInferred && date == p.end ? 'Confirm last day' : 'End here'),
          ),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: t.ink),
          icon: const Icon(Icons.delete_outline, size: 18),
          onPressed: () => run(() => deletePeriod(scope.logs, p, now), 'Period removed. Your notes and symptoms are kept'),
          label: const Text('Remove period'),
        ),
      ],
      if (canEdit && !future && p == null) ...[
        FilledButton.icon(
          icon: const Icon(Icons.water_drop_outlined, size: 18),
          onPressed: () => run(
            () => startWithUsualEnd(scope.logs, date, 'Medium', now, usual),
            usualEnd(date, usual).isBefore(today)
                ? 'Period added: ${range(date, usualEnd(date, usual))} (your usual). Tap its last day to adjust'
                : 'Period started ${shortDate(date)}',
          ),
          label: const Text('Period started here'),
        ),
        if (before != null)
          OutlinedButton(
            onPressed: () => run(() => editPeriod(scope.logs, before, before.start, date, now), 'Period now ${range(before.start, date)}'),
            child: Text('Lasted until here (from ${shortDate(before.start)})'),
          ),
      ],
      if (!future)
        FilledButton.tonal(
          onPressed: () => openSheet<bool>(context, CheckInSheet(date: date)),
          child: Text(log == null ? 'Add check-in' : 'Edit check-in'),
        ),
    ];

    final pos = p == null ? null : positionIn(periods, date);
    final long = p != null && p.end != null && p.lengthOn(p.end!) > longPeriodDays;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(longDate(date), style: context.type.titleMedium),
          if (p != null && !future && pos != null) ...[
            const SizedBox(height: Space.xs),
            Text(
              pos.of == null
                  ? 'Period day ${pos.dayNo}, in progress since ${shortDate(p.start)}'
                  : 'Period day ${pos.dayNo} of ${pos.of} · ${shortDate(p.start)} – ${shortDate(p.end!)}${p.endInferred ? ' (last day estimated)' : ''}',
              style: context.type.bodyMedium?.copyWith(color: t.inkSoft),
            ),
          ] else if (pencilled) ...[
            const SizedBox(height: Space.xs),
            Row(
              children: [
                Flexible(child: Text('Period likely continues (your usual $usual days)', style: context.type.bodyMedium?.copyWith(color: t.inkSoft))),
                const SizedBox(width: Space.sm),
                const EstimateTag(),
              ],
            ),
          ] else if (kindLabel(info.kind).isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Row(
              children: [
                Flexible(
                  child: Text(kindLabel(info.kind), style: context.type.bodyMedium?.copyWith(color: t.inkSoft)),
                ),
                if (info.kind == DayKind.predicted || info.kind == DayKind.fertile || info.kind == DayKind.ovulation) ...[
                  const SizedBox(width: Space.sm),
                  const EstimateTag(),
                ],
              ],
            ),
          ],
          if (long) ...[
            const SizedBox(height: Space.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: t.period),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    'That\'s ${p.lengthOn(p.end!)} days, longer than most periods. If a date is off, tap the real last day and choose End here. If it really lasted this long, it\'s worth mentioning to a doctor.',
                    style: context.type.bodySmall?.copyWith(color: t.ink),
                  ),
                ),
              ],
            ),
          ],
          if (summary.isNotEmpty) ...[const SizedBox(height: Space.md), Text(summary.join(' · '), style: context.type.bodyMedium)],
          if (log != null && log.notes.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            Text('“${log.notes}”', style: context.type.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
          ],
          if (future)
            Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Text(
                info.kind == DayKind.none && !pencilled ? 'Nothing estimated for this day.' : 'Future dates are estimates and will update as you log.',
                style: context.type.bodySmall,
              ),
            )
          else ...[
            const SizedBox(height: Space.md),
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: actions),
          ],
        ],
      ),
    );
  }
}
