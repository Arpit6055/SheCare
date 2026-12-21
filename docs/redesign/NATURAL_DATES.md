# Natural period dates, illustrations and caring notes

Branch `claude/project-thread-g0sbt0`, based on `claude/project-thread-yejf5l` (8a5183d).

## What was wrong (measured, not assumed)

From the emulator audit of 8a5183d and the code:

1. "Period started today" sat ~1,016 px below the fold at 412x915 (~1,163 px at 360x640). Three tap-count tests failed because of it and `check.ps1` never ran them.
2. Five different date-editing paths, two of them stacking a date dialog on a sheet. Changing an end date took 7 taps through 2 modals, and the date dialog hid your other periods.
3. A started period with no end stayed "ongoing" for 10 days, then silently became a **1-day** period (the inferred end is the last logged bleeding day, usually the start). Nothing asked when it ended.
4. The calendar's tap only selected a day. Editing hid behind an "Edit period days" mode chip.

## Benchmarks (current help pages, read 21 Dec 2026)

- Flo: "Log Period" then the end is filled in from the period length in settings; edit from the calendar. (help.flo.health, article 360015313191)
- Clue: tap days on the calendar, then "Save all". (support.helloclue.com, article 24841292585885)
- Apple Health: tap a day's oval to log; Period Notifications can ask whether your period has ended. (support.apple.com/120356)

## What changed

- **Hero action.** "Period started today" / "Period ended today" is inside the cycle card, above the fold at 360x640 and 412x915. One tap, Undo.
- **A period is a range.** The usual length (median of your known periods, else your latest, else your setup answer, else 5) pre-fills the end. A past start gets an estimated end, drawn on the calendar and kept out of statistics until you confirm it. Days still to come in a period in progress are drawn dashed.
- **The app asks about the end.** From the day after your usual length: "Has your period ended?" with "Yes, on <usual last day>", Yesterday, Today, Still going, Pick on calendar. A period whose end was never recorded gets "When did your <date> period end?" with the usual length as one tap. This fixes the silent 1-day period.
- **Back-dating** from Today: Yesterday / 2 days ago / Pick on calendar chips, one tap each.
- **One calendar for every edit.** Tap a day and its actions appear right under the month: in a period, "Start here", "End here" and "Remove period"; on a free day, "Period started here" (usual length filled in) and, up to 3 days after a period, "Lasted until here". Press, hold and drag paints or clears several days in one gesture, with haptics, saved on release with Undo. The old edit mode and date dialogs are gone from these paths; "Change dates" on Today and "Edit dates" in Insights open the calendar on that period.
- **Error prevention** keeps the existing rules (no future days, overlap merge, minimum cycle spacing) and adds a note for periods over 10 days.
- **Screen readers**: cells read "Period, day 2 of 5" (or "day 2, usually about 5 days" while in progress); pencilled days read "Period likely continues, estimate".

## Illustrations

One frame for all styles: square crop, radius 22% of size, soft pink tint, hairline edge, 600 px WebP decoded at drawn size. Placement:

| Piece | Where |
|---|---|
| Girl with heart (06) | Onboarding welcome |
| Thinking about dates (02) | Empty Today ("Your cycle starts here"), late notes |
| Body and products (11) | "How estimates work" sheet |
| It's my period (08), cramps (10), hot water bottle (12), self care (09), mirror (03), watering heart (01), water (04), twirl (05), heart (06), thinking (02) | Caring-note card, matched by message |
| Animal grid (07) | Cut into 15 "comfort buddies" (cat, bunny, hen, pony, horse, cow, frog, robin, piglet, pig, dove, lamb, sheep, fox, pup). Your buddy signs notes without a picture; pick it in Settings → Caring notes. |

Images with lettering have a spoken description; the message beside them is real text. Third-party marks are listed in THIRD_PARTY_NOTICES.md.

## Caring notes (50 messages)

`assets/care/care-messages.json`, by phase: period day 1–2, day 3+, before, after, late, any. One a day on Today, stable all day, never repeated within 30 days (tested over a simulated year: 0 repeats, a note on 326/365 days with playful on, every period day covered). Settings → Caring notes: Today note (on), Playful wording (on), Send a note on period days (off), Comfort buddy. Notifications: at most one a day, 10:00–20:00, only on the remaining usual period days plus one before the window. The text appears only with "Describe reminders" on; the lock screen always shows the neutral public version.

## Evidence

- `flutter analyze`: no issues. `flutter test`: 199 passed (177 before; 21 new care and flow tests, 2 new calendar tests, 1 calendar edit-mode test replaced). Tap-count flows: 10 passed (3 failed before).
- Tap counts (`test_goldens/tapcount_after_test.dart`, now in `tools/check.ps1`):

| Task | Before | After |
|---|---|---|
| Log period start today | 1 (off-screen, test failing) | 1, above the fold |
| Log period end today | 1 (off-screen, test failing) | 1, above the fold |
| Backfill a forgotten period (start + end) | 9 + an edit mode | 6, no modes or dialogs (incl. 2 month taps) |
| Change the last day of the latest period | 7, 2 stacked modals | 3, no modals |

- Captures: 360x640 and 412x915, light and dark, text 1.0x and 2.0x (`GOLDEN_PHASE=natural flutter test test_goldens/glass_scenes_test.dart --update-goldens`), all without layout exceptions. Android tap-target, label and contrast guidelines pass on Today and Calendar (including the day actions) at 1.0x and 2.0x.
- Not verified here: a physical device, real notification delivery for care notes, and drag painting with a real finger (verified with a simulated long press and drag).
