// The "natural" layer over the period rules: a period is a range whose end
// is pre-filled from the user's usual length, and the app asks about the end
// at the moment it's due instead of waiting to be told.
//
// Benchmarked against the current help pages of Flo ("Log Period", end
// logged automatically from the usual period length, confirm and save),
// Apple Health (Period Notifications ask whether your period has ended) and
// Clue (tap days on the calendar, save once).

import 'cycle_engine.dart';
import 'domain.dart';
import 'insights.dart';
import 'period_actions.dart';

/// Default when nothing is known yet: the middle of the common 3–7 days.
const defaultPeriodDays = 5;

/// A period longer than this is flagged for a second look (it is allowed:
/// some people do bleed longer, and that is worth noticing, not blocking).
const longPeriodDays = 10;

/// How many days the user's period usually lasts: the median of recent
/// periods whose length is known; else the latest known length; else the
/// length they gave during setup (saved as an estimated end); else 5.
int usualPeriodDays(CycleState s) {
  final pl = periodLength(s);
  if (pl != null) return pl.typical.clamp(2, longPeriodDays);
  final latestKnown = s.periods.reversed.where((p) => p.lengthKnown).firstOrNull;
  if (latestKnown != null) return latestKnown.lengthOn(latestKnown.end!).clamp(2, longPeriodDays);
  final fromSetup = s.periods.reversed.where((p) => p.endFromUsual).firstOrNull;
  if (fromSetup != null) return fromSetup.lengthOn(fromSetup.end!).clamp(1, longPeriodDays);
  return defaultPeriodDays;
}

/// The day a period that started on [start] would usually end.
DateTime usualEnd(DateTime start, int usual) => day(start).add(Duration(days: usual - 1));

/// A period started on [date] (see [startPeriod]) with its end pencilled in
/// [usual] days later when that day is already past, so a past period added
/// from the calendar is a whole range in one tap, like Flo. The pencilled end
/// is flagged as estimated (left out of length statistics) until the user
/// sets the real one. It never reaches the next period. If the start instead
/// corrected an existing period (see [periodStartingSoonAfter]), that
/// period's end is kept.
Change startWithUsualEnd(List<DailyLog> logs, DateTime date, String flow, DateTime today, int usual) {
  final c = startPeriod(logs, date, flow, today);
  if (c.summary != null) return c;
  final d = day(date), t = day(today);
  var end = usualEnd(d, usual);
  // A period starting today or recently stays open: it's still going.
  if (!end.isBefore(t)) return c;
  final next = periodsFrom(logs, t).where((p) => p.start.isAfter(d)).firstOrNull;
  if (next != null && !end.isBefore(next.start)) end = next.start.subtract(const Duration(days: 1));
  if (end.isBefore(d)) return c;
  final byDate = {for (final l in logs) l.date: l, for (final l in c.save) l.date: l};
  final saved = [...c.save];
  final i = saved.indexWhere((l) => l.date == dateKey(end));
  final log = i >= 0 ? saved[i] : (byDate[dateKey(end)] == null ? DailyLog(date: dateKey(end)) : DailyLog.fromJson(byDate[dateKey(end)]!.toJson()));
  setPeriodEnd(log, true, estimated: true);
  if (i >= 0) {
    saved[i] = log;
  } else {
    saved.add(log);
  }
  return Change(saved, c.delete, c.summary);
}

/// What to ask about the latest period's end today, if anything.
sealed class EndQuestion {
  const EndQuestion();
}

/// A period in progress has reached or passed its usual length: "Has your
/// period ended?", with the usual last day as the one-tap answer.
class OngoingEnd extends EndQuestion {
  final Period period;
  final DateTime suggested;
  const OngoingEnd(this.period, this.suggested);
}

/// The latest period's end was never recorded and only its first day is
/// known (it was logged, then forgotten). Shown for about two months.
class MissingEnd extends EndQuestion {
  final Period period;
  final DateTime suggested;
  const MissingEnd(this.period, this.suggested);
}

/// [snoozedOn] is the date the user last answered "still going".
EndQuestion? endQuestion(CycleState s, DateTime today, {String? snoozedOn}) {
  final t = day(today);
  final usual = usualPeriodDays(s);
  final current = s.current;
  if (current != null) {
    final suggested = usualEnd(current.start, usual);
    // Ask from the day after the usual last day: on that day itself the
    // period may well still be going.
    if (t.isAfter(suggested) && snoozedOn != dateKey(t)) return OngoingEnd(current, suggested);
    return null;
  }
  final last = s.latest;
  if (last == null || last.end == null) return null;
  if (last.endInferred && !last.endFromUsual && last.end == last.start && t.difference(last.start).inDays <= 60) {
    var suggested = usualEnd(last.start, usual);
    if (suggested.isAfter(t)) suggested = t;
    return MissingEnd(last, suggested);
  }
  return null;
}

/// Where [date] sits in a period, for labels like "Period, day 2 of 5".
/// [of] is null while the period is in progress.
({int dayNo, int? of})? positionIn(List<Period> periods, DateTime date) {
  final d = day(date);
  for (final p in periods) {
    if (p.contains(d)) {
      return (dayNo: d.difference(p.start).inDays + 1, of: p.end == null ? null : p.lengthOn(p.end!));
    }
  }
  return null;
}

/// The period that ended shortly before [date] (within three days and with no
/// period in between), so the calendar can offer "It lasted until here".
Period? periodEndingShortlyBefore(List<Period> periods, DateTime date) {
  final d = day(date);
  Period? best;
  for (final p in periods) {
    final e = p.end;
    if (e == null || !e.isBefore(d)) continue;
    if (d.difference(e).inDays <= 3) best = p;
  }
  if (best == null) return null;
  if (periods.any((p) => p.start.isAfter(best!.start) && !p.start.isAfter(d))) return null;
  return best;
}
