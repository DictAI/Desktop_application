---
id: TASK-FE-006.03
plan: PLAN-FE-006
title: Dark vertical equal-width tab bar trial
status: review
owner: /root
depends_on: []
scope:
  - lib/core/shell/main_shell.dart
  - test/core/router/ios_navigation_test.dart
planned_paths: []
---
## Goal
Only mobile bottom tab visual presentation, following the attached reference proportions without glass. Preserve light horizontal version locally.
## Acceptance criteria
Opaque dark-grey capsule, black moving capsule, four equal widths, larger icons above text, selected mint and unselected white/neutral, foreground interpolation driven by moving capsule, no gradient, overlay or ripple. Existing routes, retained branch state, transitions, header and all other feature code unchanged.
## Verification
PASS Dart format, analyze (no errors/warnings; two existing SDK informational lints), git diff --check. PASS 13/13 host Flutter navigation checks across 320/375/430 and large-text landscape, including geometry, colors, routes, rapid retarget, and retained state. PASS 1/1 actual app capture, 125 frames at 30 fps; all JPEG and GIF frames decode, MOV contains those frames bit-for-bit. System video playback not verified. CoreSimulatorService connection refused. Independent review PASS.
## Result
Light horizontal variant saved before changes at ../redesign/backups/tab-bar-light-v1 with SHA256 and restoration instructions. Mobile tab bar now uses #1C1C1E track, black indicator, four equal widths, icons 26 and Manrope labels 11; single 280ms rect tween and per-button overlap-driven foreground colors. No visual gradient or per-tab background. App-level dark background and all other source code unchanged. Preview and recording under ../redesign/preview/navigation-vertical. No commit/push/deploy.
