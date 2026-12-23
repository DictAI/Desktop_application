---
id: TASK-FE-012.01
plan: PLAN-FE-012
title: Fixed result sheet and audio controls
status: review
owner: /root
depends_on: []
scope:
  - lib/features/results/presentation/result_detail_screen.dart
  - lib/features/results/presentation/audio_player.dart
  - lib/features/results/presentation/result_detail_notifier.dart
planned_paths: []
---
## Acceptance criteria
Fixed header with shared status pill, gradient player with share and clamped 15s seek, two-pane interactive transition, retained pane scrolling, text share and status recovery. Preserve route context and other page designs.
## Verification
Targeted host tests and simulator screenshots/interaction capture.

Previous simulator capture and host regression checks cover fixed layout, native share, player seeks and playback, gestures and independent scrolling. Final combined host test passes real audio controller state retention during partial/cancelled/completed pane swipe and export. Physical device and live combined backend session were not run. No production changes during continuation.
