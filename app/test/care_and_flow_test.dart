// Caring notes (phase, no-repeat, playful toggle, notification plan and
// privacy) and the natural period flow (usual length, pre-filled ends, the
// "has it ended?" question, day positions).

import 'dart:io';

import 'package:avela/care.dart';
import 'package:avela/cycle_engine.dart';
import 'package:avela/domain.dart';
import 'package:avela/period_actions.dart';
import 'package:avela/period_flow.dart';
import 'package:avela/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime d(int y, int m, int dd) => DateTime.utc(y, m, dd);

List<DailyLog> apply(List<DailyLog> logs, Change c) {
  final byDate = {for (final l in logs) l.date: l};
  for (final k in c.delete) {
    byDate.remove(k);
  }
  for (final l in c.save) {
    byDate[l.date] = l;
  }
  return byDate.values.toList();
}

List<DailyLog> rec(DateTime start, DateTime end) => [
  DailyLog(date: dateKey(start), flow: 'Medium', periodStart: true),
  DailyLog(date: dateKey(end), flow: 'Light', periodEnd: true),
];

void main() {
  final messages = parseCareMessages(File('assets/care/care-messages.json').readAsStringSync());
  final today = d(2026, 3, 20);

  group('care messages file', () {
    test('50 unique messages, every phase covered, every picture known', () {
      expect(messages.length, 50);
      expect(messages.map((m) => m.id).toSet().length, 50);
      expect(messages.map((m) => m.text).toSet().length, 50);
      for (final p in CarePhase.values) {
        expect(messages.where((m) => m.phase == p), isNotEmpty, reason: p.key);
      }
      const known = {'01', '02', '03', '04', '05', '06', '08', '09', '10', '11', '12'};
      for (final m in messages.where((m) => m.art != null)) {
        expect(known, contains(m.art), reason: 'message ${m.id}');
      }
    });

    test('honesty: no pregnancy, diet, weight or medical-claim words', () {
      final banned = RegExp(r'pregnan|fertil|ovulat|diet|calorie|weight|cure|treat(s|ment)? (cramps|pain)|diagnos', caseSensitive: false);
      for (final m in messages) {
        expect(banned.hasMatch(m.text), isFalse, reason: m.text);
      }
    });

    test('playful lines exist and include the chocolate and hug ones', () {
      final playful = messages.where((m) => m.playful).map((m) => m.text).join(' | ');
      expect(playful, contains('chocolate'));
      expect(playful, contains('hug'));
    });
  });

  group('phase', () {
    test('period day 1-2 early, 3+ late', () {
      final logs = [...rec(d(2026, 1, 20), d(2026, 1, 24)), DailyLog(date: dateKey(d(2026, 3, 19)), flow: 'Medium', periodStart: true)];
      expect(carePhase(cycleState(logs, today), today), CarePhase.periodEarly);
      expect(carePhase(cycleState(logs, d(2026, 3, 21)), d(2026, 3, 21)), CarePhase.periodLate);
    });

    test('after a period, before the next, late, and otherwise any', () {
      final logs = [...rec(d(2026, 1, 1), d(2026, 1, 5)), ...rec(d(2026, 1, 29), d(2026, 2, 2)), ...rec(d(2026, 2, 26), d(2026, 3, 2))];
      final after = d(2026, 3, 5);
      expect(carePhase(cycleState(logs, after), after), CarePhase.afterPeriod);
      final s = cycleState(logs, d(2026, 3, 15));
      final pre = s.estimate!.earliest.subtract(const Duration(days: 2));
      expect(carePhase(cycleState(logs, pre), pre), CarePhase.prePeriod);
      final mid = d(2026, 3, 12);
      expect(carePhase(cycleState(logs, mid), mid), anyOf(CarePhase.any, CarePhase.prePeriod));
      final lateDay = s.estimate!.latest.add(const Duration(days: 4));
      expect(carePhase(cycleState(logs, lateDay), lateDay), CarePhase.late);
    });
  });

  group('selection', () {
    test('stable within a day, and in the right phase', () {
      final a = pickCare(messages, CarePhase.periodEarly, today, const {})!;
      final b = pickCare(messages, CarePhase.periodEarly, today, const {})!;
      expect(a.id, b.id);
      expect(a.phase, CarePhase.periodEarly);
    });

    test('a message shown today stays today', () {
      final shown = pickCare(messages, CarePhase.periodLate, today, const {})!;
      final again = pickCare(messages, CarePhase.periodLate, today, {shown.id: dateKey(today)})!;
      expect(again.id, shown.id);
    });

    test('never repeats within 30 days over a year of real 28-day cycles (with and without playful)', () {
      CarePhase phaseOn(int cycleDay) => cycleDay <= 2
          ? CarePhase.periodEarly
          : cycleDay <= 5
          ? CarePhase.periodLate
          : cycleDay <= 12
          ? CarePhase.afterPeriod
          : cycleDay >= 23
          ? CarePhase.prePeriod
          : CarePhase.any;
      for (final playful in [true, false]) {
        final seen = <int, String>{};
        final last = <int, DateTime>{};
        var repeats = 0, shown = 0, periodDaysMissing = 0;
        for (var i = 0; i < 365; i++) {
          final day = today.add(Duration(days: i));
          final phase = phaseOn(i % 28 + 1);
          final m = pickCare(messages, phase, day, seen, playful: playful);
          if (m == null) {
            if (phase == CarePhase.periodEarly || phase == CarePhase.periodLate) periodDaysMissing++;
            continue;
          }
          shown++;
          if (last[m.id] != null && day.difference(last[m.id]!).inDays < careNoRepeatDays) repeats++;
          last[m.id] = day;
          seen[m.id] = dateKey(day);
        }
        expect(repeats, 0, reason: 'playful=$playful');
        expect(periodDaysMissing, 0, reason: 'every period day gets a note (playful=$playful)');
        // ignore: avoid_print
        print('playful=$playful: a note on $shown of 365 days');
      }
    });

    test('within the phase pool, no repeat until the pool is used up', () {
      final seen = <int, String>{};
      final pool = messages.where((m) => m.phase == CarePhase.periodEarly).length;
      final ids = <int>[];
      for (var i = 0; i < pool; i++) {
        final day = today.add(Duration(days: i));
        final m = pickCare(messages, CarePhase.periodEarly, day, seen)!;
        ids.add(m.id);
        seen[m.id] = dateKey(day);
      }
      expect(ids.toSet().length, pool);
    });

    test('playful off: never a playful line', () {
      for (var i = 0; i < 40; i++) {
        for (final p in CarePhase.values) {
          final m = pickCare(messages, p, today.add(Duration(days: i)), const {}, playful: false);
          expect(m?.playful, isNot(true));
        }
      }
    });

    test('seen map is pruned to 60 days', () {
      final seen = {1: dateKey(today.subtract(const Duration(days: 90))), 2: dateKey(today.subtract(const Duration(days: 10)))};
      final out = careSeenAfter(seen, 3, today);
      expect(out.keys, unorderedEquals(['2', '3']));
    });
  });

  group('care notifications', () {
    test('one a day on the remaining usual period days, none today, no repeats', () {
      final logs = [...rec(d(2026, 1, 20), d(2026, 1, 24)), ...rec(d(2026, 2, 18), d(2026, 2, 22)), DailyLog(date: dateKey(d(2026, 3, 19)), flow: 'Medium', periodStart: true)];
      final s = cycleState(logs, today);
      final notes = planCare(s, messages, today, const {}, usualDays: usualPeriodDays(s));
      expect(usualPeriodDays(s), 5);
      expect(notes.map((n) => n.date), [d(2026, 3, 21), d(2026, 3, 22), d(2026, 3, 23)]);
      expect(notes.map((n) => n.message.id).toSet().length, notes.length);
    });

    test('between periods: a single note three days before the window', () {
      final logs = [...rec(d(2026, 1, 1), d(2026, 1, 5)), ...rec(d(2026, 1, 29), d(2026, 2, 2)), ...rec(d(2026, 2, 26), d(2026, 3, 2))];
      final s = cycleState(logs, d(2026, 3, 8));
      final notes = planCare(s, messages, d(2026, 3, 8), const {}, usualDays: 5);
      expect(notes, hasLength(1));
      expect(notes.single.date, s.estimate!.earliest.subtract(const Duration(days: 3)));
      expect(notes.single.message.phase, anyOf(CarePhase.prePeriod, CarePhase.any));
    });

    test('lock-screen privacy: neutral text unless "Describe reminders" is on; daytime only', () {
      final note = CareNote(d(2026, 3, 21), messages.first);
      final neutral = careEvents([note], const ReminderPrefs(hour: 7, minute: 30)).single.toJson();
      expect(neutral['text'], neutralText);
      expect(neutral['title'], careTitle);
      expect(neutral['time'], '10:00');
      final detailed = careEvents([note], const ReminderPrefs(detailed: true, hour: 22)).single.toJson();
      expect(detailed['text'], messages.first.text);
      expect(detailed['time'], '20:00');
      expect(careTime(const ReminderPrefs(hour: 13, minute: 15)), '13:15');
    });
  });

  group('natural period flow', () {
    test('usual length: median of known, else latest, else setup answer, else 5', () {
      expect(usualPeriodDays(cycleState([], today)), defaultPeriodDays);
      final one = rec(d(2026, 2, 1), d(2026, 2, 3));
      expect(usualPeriodDays(cycleState(one, today)), 3);
      final three = [...rec(d(2026, 1, 1), d(2026, 1, 6)), ...rec(d(2026, 1, 29), d(2026, 2, 4)), ...rec(d(2026, 2, 26), d(2026, 3, 3))];
      expect(usualPeriodDays(cycleState(three, today)), 6);
      final setup = recallLogs([RecalledPeriod(d(2026, 2, 1))], 4, today);
      expect(usualPeriodDays(cycleState(setup, today)), 4);
    });

    test('a past start fills in the usual length as an estimated end', () {
      final logs = rec(d(2026, 1, 1), d(2026, 1, 5));
      final out = apply(logs, startWithUsualEnd(logs, d(2026, 2, 1), 'Medium', today, 5));
      final p = periodsFrom(out, today).last;
      expect(p.start, d(2026, 2, 1));
      expect(p.end, d(2026, 2, 5));
      expect(p.endFromUsual, isTrue);
      expect(p.lengthKnown, isFalse, reason: 'kept out of statistics until confirmed');
    });

    test('a recent start stays open; the pencilled end never reaches the next period', () {
      final open = apply([], startWithUsualEnd([], d(2026, 3, 18), 'Medium', today, 5));
      expect(periodsFrom(open, today).single.ongoing, isTrue);
      final logs = rec(d(2026, 3, 1), d(2026, 3, 4));
      // A start 20 days before the next period, usual length 25 (clamped by the next start).
      final out = apply(logs, startWithUsualEnd(logs, d(2026, 2, 8), 'Medium', today, 10));
      final p = periodsFrom(out, today).firstWhere((p) => p.start == d(2026, 2, 8));
      expect(p.end!.isBefore(d(2026, 3, 1)), isTrue);
    });

    test('"has your period ended?" from the day after the usual length; snooze for today', () {
      final logs = [...rec(d(2026, 1, 20), d(2026, 1, 24)), ...rec(d(2026, 2, 18), d(2026, 2, 22)), DailyLog(date: dateKey(d(2026, 3, 14)), flow: 'Medium', periodStart: true)];
      expect(endQuestion(cycleState(logs, d(2026, 3, 18)), d(2026, 3, 18)), isNull, reason: 'day 5 of a usual 5');
      final q = endQuestion(cycleState(logs, d(2026, 3, 19)), d(2026, 3, 19));
      expect(q, isA<OngoingEnd>());
      expect((q as OngoingEnd).suggested, d(2026, 3, 18));
      expect(endQuestion(cycleState(logs, d(2026, 3, 19)), d(2026, 3, 19), snoozedOn: '2026-03-19'), isNull);
      // One tap answers it: a recorded end, no longer a question.
      final out = apply(logs, endPeriod(logs, q.suggested, d(2026, 3, 19)));
      expect(endQuestion(cycleState(out, d(2026, 3, 19)), d(2026, 3, 19)), isNull);
    });

    test('a forgotten end (only day 1 saved) is asked about with the usual length', () {
      final logs = [...rec(d(2026, 1, 1), d(2026, 1, 5)), DailyLog(date: dateKey(d(2026, 2, 1)), flow: 'Medium', periodStart: true)];
      final t = d(2026, 2, 20);
      final q = endQuestion(cycleState(logs, t), t);
      expect(q, isA<MissingEnd>());
      expect((q as MissingEnd).suggested, d(2026, 2, 5));
    });

    test('positions read as "day 2 of 5"', () {
      final ps = periodsFrom(rec(d(2026, 3, 1), d(2026, 3, 5)), today);
      expect(positionIn(ps, d(2026, 3, 2)), (dayNo: 2, of: 5));
      expect(positionIn(ps, d(2026, 3, 9)), isNull);
    });

    test('"lasted until here" only within three days of the end, with nothing between', () {
      final ps = periodsFrom([...rec(d(2026, 3, 1), d(2026, 3, 4))], today);
      expect(periodEndingShortlyBefore(ps, d(2026, 3, 7))?.start, d(2026, 3, 1));
      expect(periodEndingShortlyBefore(ps, d(2026, 3, 8)), isNull);
      expect(periodEndingShortlyBefore(ps, d(2026, 3, 15)), isNull);
    });
  });
}
