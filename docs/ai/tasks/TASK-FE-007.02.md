---
id: TASK-FE-007.02
plan: PLAN-FE-007
title: Soft shared shell navigation boundaries
status: review
owner: /root
depends_on: []
scope:
  - lib/core/shell/main_shell.dart
planned_paths: []
---
## Goal
Short black-to-transparent gradients at shared mobile navigation edges; header, tab styling, positions and interaction unchanged.
## Context
Explicit user selection 2026-12-22. Snapshot ../redesign/backups/record-screen-before-20261222.
## Acceptance criteria
- [x] Only background fade changes, navigation geometry stays the same.
- [x] Existing navigation tests and independent review recorded.
## Implementation notes
Non-interactive overlay at body edges, without changing body constraints.
## Verification
PASS: all 20 host navigation tests including gesture arena, branch retention, async exit guard and tab geometry. Main shell fixture capture confirms fixed header and tab rectangles. Dart analysis has no errors or warnings; only pre-existing SDK info. Native simulator NOT RUN.
## Result
18 logical pixel black-to-transparent fade at either body edge, pointer transparent, with black navigation backdrop. Existing bar/hit targets and content layout unchanged. Independent review complete. No user acceptance.
