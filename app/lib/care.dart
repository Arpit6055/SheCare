// Caring notes: short, kind messages for the Today screen and, if the user
// turns them on, one notification a day around their period.
//
// The 50 messages live in assets/care/care-messages.json, each tagged with
// the moment it fits (its phase), a tone (warm or playful) and an optional
// illustration. Selection is a pure function of the cycle state, the date and
// what was shown recently, so it is testable and the same all day.
//
// Rules (from the message file's own _rules block):
// * by phase; "any" messages fill in when a phase has nothing fresh;
// * never the same message twice within [careNoRepeatDays] days;
// * playful messages only while the user keeps "Playful wording" on;
// * no medical, diet or fertility claims (the copy was written to that).

import 'dart:convert';

import 'package:flutter/services.dart';

import 'cycle_engine.dart';
import 'domain.dart';

const careNoRepeatDays = 30;

enum CarePhase {
  periodEarly('period_early'),
  periodLate('period_late'),
  prePeriod('pre_period'),
  afterPeriod('after_period'),
  late('late'),
  any('any');

  final String key;
  const CarePhase(this.key);
  static CarePhase? parse(String s) => values.where((p) => p.key == s).firstOrNull;
}

class CareMessage {
  final int id;
  final CarePhase phase;
  final bool playful;
  final String? art;
  final String text;
  const CareMessage(this.id, this.phase, this.text, {this.playful = false, this.art});

  static CareMessage? fromJson(Map<String, dynamic> j) {
    final phase = CarePhase.parse(j['phase'] as String? ?? '');
    final id = (j['id'] as num?)?.toInt();
    final text = (j['text'] as String? ?? '').trim();
    if (phase == null || id == null || text.isEmpty) return null;
    return CareMessage(id, phase, text, playful: j['tone'] == 'playful', art: j['art'] as String?);
  }
}

List<CareMessage> parseCareMessages(String json) {
  final data = jsonDecode(json) as Map<String, dynamic>;
  return [
    for (final m in data['messages'] as List? ?? const [])
      ?CareMessage.fromJson(Map<String, dynamic>.from(m as Map)),
  ];
}

/// The bundled messages, loaded once at start-up. Empty until then (and in
/// widget tests that don't load it), in which case nothing is shown.
class CareLibrary {
  static List<CareMessage> messages = const [];
  static Future<void> load() async {
    try {
      messages = parseCareMessages(await rootBundle.loadString('assets/care/care-messages.json'));
    } catch (_) {
      messages = const [];
    }
  }
}

/// User choices, stored under the `care` setting.
class CarePrefs {
  /// A note on the Today screen.
  final bool today;

  /// Playful lines such as "Treat yourself to chocolate today, girl".
  final bool playful;

  /// One notification a day on period days (and one shortly before).
  final bool notify;
  const CarePrefs({this.today = true, this.playful = true, this.notify = false});

  factory CarePrefs.from(Map<String, dynamic> settings) {
    final c = Map<String, dynamic>.from(settings['care'] as Map? ?? const {});
    return CarePrefs(today: c['today'] != false, playful: c['playful'] != false, notify: c['notify'] == true);
  }
  Map<String, dynamic> toJson() => {'today': today, 'playful': playful, 'notify': notify};
  CarePrefs copyWith({bool? today, bool? playful, bool? notify}) =>
      CarePrefs(today: today ?? this.today, playful: playful ?? this.playful, notify: notify ?? this.notify);
}

/// Message id -> the date (yyyy-mm-dd) it was last shown. Stored under
/// `careSeen`.
Map<int, String> careSeenFrom(Map<String, dynamic> settings) {
  final raw = Map<String, dynamic>.from(settings['careSeen'] as Map? ?? const {});
  return {
    for (final e in raw.entries)
      if (int.tryParse(e.key) case final id? when e.value is String) id: e.value as String,
  };
}

/// [seen] with [id] shown on [date], dropping entries older than twice the
/// no-repeat window so the stored map stays small.
Map<String, String> careSeenAfter(Map<int, String> seen, int id, DateTime date) {
  final cutoff = dateKey(day(date).subtract(const Duration(days: careNoRepeatDays * 2)));
  return {
    for (final e in seen.entries)
      if (e.value.compareTo(cutoff) >= 0) '${e.key}': e.value,
    '$id': dateKey(date),
  };
}

/// Which moment [date] is, for choosing a message.
/// * bleeding day 1–2 and 3+ of a period in progress;
/// * late: the estimated window has passed with no new period;
/// * after: within a week after the last period ended;
/// * before: the five days before the estimated window opens;
/// * otherwise any.
CarePhase carePhase(CycleState s, DateTime date) {
  final t = day(date);
  final current = s.current;
  if (current != null) {
    return t.difference(current.start).inDays < 2 ? CarePhase.periodEarly : CarePhase.periodLate;
  }
  if (s.status == Status.late) return CarePhase.late;
  final last = s.latest;
  if (last?.end != null) {
    final since = t.difference(last!.end!).inDays;
    if (since >= 1 && since <= 7) return CarePhase.afterPeriod;
  }
  final e = s.estimate;
  if (e != null) {
    final until = e.earliest.difference(t).inDays;
    if (until >= 1 && until <= 5) return CarePhase.prePeriod;
  }
  return CarePhase.any;
}

/// The message for [phase] on [date].
///
/// A message already shown today (in this phase) is shown again, so the note
/// doesn't change every time the screen rebuilds. Otherwise: the phase's
/// messages not shown in the last [careNoRepeatDays] days; if none, the
/// fresh "any" messages; if none, nothing (no repeats within the window). Among
/// candidates the pick rotates by date, so it's stable within a day.
CareMessage? pickCare(List<CareMessage> all, CarePhase phase, DateTime date, Map<int, String> seen, {bool playful = true}) {
  final t = day(date);
  final todayKey = dateKey(t);
  final allowed = all.where((m) => playful || !m.playful).toList();
  final inPhase = allowed.where((m) => m.phase == phase).toList();
  final anyPhase = allowed.where((m) => m.phase == CarePhase.any).toList();
  for (final m in [...inPhase, ...anyPhase]) {
    if (seen[m.id] == todayKey) return m;
  }
  final cutoff = dateKey(t.subtract(const Duration(days: careNoRepeatDays - 1)));
  bool fresh(CareMessage m) {
    final s = seen[m.id];
    return s == null || s.compareTo(cutoff) < 0;
  }

  final epochDay = t.difference(DateTime.utc(2020)).inDays;
  CareMessage rotate(List<CareMessage> list) {
    final sorted = [...list]..sort((a, b) => a.id.compareTo(b.id));
    return sorted[epochDay % sorted.length];
  }

  final freshPhase = inPhase.where(fresh).toList();
  if (freshPhase.isNotEmpty) return rotate(freshPhase);
  final freshAny = anyPhase.where(fresh).toList();
  if (freshAny.isNotEmpty) return rotate(freshAny);
  // Everything that fits was shown in the last month: show nothing rather
  // than repeat. (This only happens on quiet mid-cycle days; period days
  // have their own pool plus the general one.)
  return null;
}

/// One planned care notification.
class CareNote {
  final DateTime date;
  final CareMessage message;
  const CareNote(this.date, this.message);
}

/// Care notifications for the coming days, at most one a day:
/// * during a period in progress, each remaining day up to its usual length
///   (at most a week ahead);
/// * otherwise one, three days before the estimated window opens.
/// Never today (the Today note covers today), and never two days running
/// outside a period. Selection is simulated forward so the no-repeat rule
/// holds across the planned days too.
List<CareNote> planCare(
  CycleState s,
  List<CareMessage> all,
  DateTime today,
  Map<int, String> seen, {
  required int usualDays,
  bool playful = true,
}) {
  final t = day(today);
  final seenSim = {...seen};
  final notes = <CareNote>[];
  void add(DateTime d, CarePhase phase) {
    final m = pickCare(all, phase, d, seenSim, playful: playful);
    if (m == null) return;
    seenSim[m.id] = dateKey(d);
    notes.add(CareNote(d, m));
  }

  final current = s.current;
  if (current != null) {
    final lastDay = current.start.add(Duration(days: usualDays - 1));
    for (var d = t.add(const Duration(days: 1)); !d.isAfter(lastDay) && d.difference(t).inDays <= 7; d = d.add(const Duration(days: 1))) {
      add(d, d.difference(current.start).inDays < 2 ? CarePhase.periodEarly : CarePhase.periodLate);
    }
    return notes;
  }
  final e = s.estimate;
  if (e != null && s.status != Status.late) {
    final d = e.earliest.subtract(const Duration(days: 3));
    if (d.isAfter(t)) add(d, CarePhase.prePeriod);
  }
  return notes;
}
