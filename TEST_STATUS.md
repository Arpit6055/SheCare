# Avela verification record

## M1 — emulator gate passed

- Flutter 3.47.5 / Dart 3.13.5 toolchain installed locally for this project.
- Static analysis: passed, no issues (16 October 2026).
- Unit/widget tests: 9 passed, including 250 synthetic histories and 2x text scaling. Regular, irregular, sparse, excluded-only, recency weighting, stale forecasts, leap dates, context segmentation and onboarding validation covered.
- Fixed floating-point rounding that could extend an otherwise exact range by one day.
- Android debug APK compiled and installed. Android 10 integration passed: encrypted file inspection, wrong PIN, persisted data, deletion, logging through the UI and relock on leaving the app. Log: `.tooling/m1-integration.log`.
- Physical-device testing: pending; target is Android 10, model unspecified.
- Physical biometrics and notification delivery still require device checks.

## M2 — emulator gate passed

- 128 unique built-in tags, custom tags, measurements, pain regions, descriptive insights and retrospective temperature-shift detection implemented.
- 14 unit/widget tests passed; advanced field persistence and daily logging/relock passed on Android 10 (`.tooling/m2-integration.log`).
- Fixed civil-date normalization and temperature unit switching; sparse insights do not substitute zero for missing values.
- M3 completed next; see below.

## M3 — emulator gate passed

- Optional condition templates, life context segmentation, adult confirmation, evidence-limited fertility ranges and configurable safety prompts implemented.
- 18 unit/widget tests passed and static analysis clean. Android 10 storage/logging/relock regression passed (`.tooling/m3-integration.log`).
- No wearable work, per approved scope. Clinical validation and physical biometric checks remain pending.
- M4 in progress.

## Redesign — emulator gate passed (5 December 2026)

- Static analysis clean. **82 unit and widget tests passed.** Cycle engine 28, period actions 19, reminders 5, modes and prompts 5, plus the existing backup, prediction, health and widget suites.
- Android 10 integration passed (2 tests): encrypted persistence, wrong PIN, relock, deletion, logging a period through the new UI, turning the app lock off and on without data loss, and 4-digit PIN unlock from the number pad.
- Upgrade from the previous build verified on the emulator: same PIN, data intact.
- Daily reminder delivery with neutral text verified on the emulator. Release APK has no INTERNET permission.
- Details: `docs/VERIFICATION.md`. Still pending: physical devices (Android 13+ permission, biometrics), clinician review, privacy policy, Play declarations.

No claims of clinical validation, release readiness or real-device acceptance have been made.

## Natural period dates, illustrations, caring notes (21 December 2026)

- Static analysis clean. **199 unit and widget tests passed**; tap-count flows 10/10 (3 failed on 8a5183d) and now part of `tools/check.ps1`.
- Captures across 360x640 / 412x915, light/dark, 1.0x/2.0x render with no layout exceptions; tap-target, label and contrast guidelines pass on Today and Calendar.
- Details and before/after tap counts: `docs/redesign/NATURAL_DATES.md`. Not yet run on the emulator or a physical device.

## Buddy Hop redone (21 December 2026)

- Static analysis clean. **220 unit and widget tests passed**; tap-count flows 10/10.
- Game engine 13 tests: narrowest timing window 450 ms; 10,000-obstacle gap check per pace; a timed bot clears 2,000 obstacles per pace with no bump while clouds, bees and power-ups are in play; everything in the air keeps a full held hop of clear ground on both sides.
- Game screen 8 tests, including a 45 s autopilot run that lands on clouds, earns postcards mid-run and shows the 100-point banner, and Android tap-target, label and contrast guidelines on the start controls and the end sheet at 360x640, light and dark, 1.0x and 2.0x.
- Not yet run on the emulator or a physical device (frame rate, real-finger feel).

## Buddy Hop: landscape, postcard fixes (22 December 2026)

- Static analysis clean. **227 unit and widget tests passed**; tap-count flows 10/10.
- Emulator run of c6b46b5 (Gemini) found the end sheet listing the same postcards up to 135 times and its close button not responding. Cause: the game page read a stale copy of the settings, and each re-read reset the list of owned postcards. Fixed; a new test reproduces the bug on the old code (75 copies) and passes on the fix.
- The game turns the phone sideways (landscape) and hides the system bars, and restores both on exit (tested). Accessibility guidelines pass at 800x360 as well as 360x640, light and dark, 1.0x and 2.0x.
