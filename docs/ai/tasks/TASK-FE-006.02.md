---
id: TASK-FE-006.02
plan: PLAN-FE-006
title: Light neutral tab bar palette
status: review
owner: /root
depends_on: []
scope:
  - lib/core/shell/main_shell.dart
planned_paths: []
---
## Goal
Use the user-selected light neutral reference palette only in the bottom mobile tab bar. Keep header, dark app background, layout, labels, and animations unchanged.
## Acceptance criteria
Light grey track, near-white indicator, black active foreground, neutral grey inactive foreground; minimum contrast 4.5:1 for labels; previous mint variant recoverable.
## Verification
PASS Dart format and analyze (no errors/warnings; one existing SDK informational lint). PASS 13/13 host Flutter navigation tests and 1/1 real widget capture with fixture data. PASS git diff --check and independent review. Native simulator not exercised.
## Result
Changed only local palette of mobile tab bar: #E6E6E6 track, #FCFCFC selected, #111111 selected ink, #626262 muted ink. Contrast 4.89:1 inactive, 18.41:1 active. Previous mint version backed up in ../redesign/backups/tab-bar-mint-v1. No geometry, motion, header, feature screen, backend, or desktop changes; no commit. Preview ../redesign/preview/navigation-light/Sobrano_navigation_light.png.
