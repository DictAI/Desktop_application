---
id: TASK-FE-007.03
plan: PLAN-FE-007
title: Lower idle settings and white upload capsule
status: review
owner: /root
depends_on: []
scope:
  - lib/features/record/presentation/record_screen.dart
  - test/features/record/ios_record_flow_test.dart
  - test/features/record/record_screen_capture_test.dart
planned_paths: []
---
## Goal
Only change the gap before Speech language and the appearance of Upload Audio. Keep existing heading/mic/upload row position, settings internal rhythm and animation.
## Acceptance criteria
- Adaptive extra gap uses body height (already bounded by shell and Safe Area).
- White pill/black Manrope text, external muted or, 48px accessible target; no pressed effect.
- Existing state transitions, upload and selection remain intact.
## Verification
Focused host widget checks, motion test and static analysis; independent review.
## Result
Applied adaptive 0–40 logical px gap, scaled down for compact/large-text viewports. Compensated alignment keeps the top composition in place; within constrained scroll layout position may adjust if less room. White 48px capsule, black Manrope text, external muted or. The UI state/animation and upload handler remain unchanged.
- PASS: 52/52 focused host record/anonymous/discard tests and 1/1 motion/capture test. Widths 320/375/430 and text scaling, landscape and return verified.
- PASS: Dart format and analyze without errors/warnings (3 existing SDK infos), git diff --check.
- PASS: independent reviewer visually compared 390×844 host renders and confirmed active Recording/Paused PNGs byte-identical to previous renders. No remaining actionable findings.
- NOT RUN: native iPhone/simulator. Screenshot is a real widget render using fixture state, not a physical device.
- Backup: ../redesign/backups/record-spacings-before-20261222/. No commit/push/deploy. No user acceptance of this task yet.
