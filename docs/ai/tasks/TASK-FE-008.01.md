---
id: TASK-FE-008.01
plan: PLAN-FE-008
title: Workspaces fixed header, search and member cards
status: review
owner: /root
depends_on: []
scope:
  - lib/core/theme/sobrano.dart
  - lib/core/theme/sobrano_controls.dart
  - lib/features/record/presentation/record_screen.dart
  - lib/features/workspace/data/workspace_api.dart
  - lib/features/workspace/presentation/workspaces_screen.dart
planned_paths: []
---
## Goal
Pinned Manrope title and search/create row, neutral existing card surface, actual accepted member count/avatar data and contextual invitation recovery.
## Acceptance criteria
- Shared heading style is identical to Record; search filters live; plus opens existing create dialog.
- Existing card/face components render a management layout and at most four stable actual members, using profile avatar and membership inbox avatar bytes.
- Header and shell stay fixed; list clips/fades below the search and scrolls clear of the tab bar.
- Existing invitations, ownership and Personal recording behavior are preserved.
## Verification
See TASK-FE-008.02 and REVIEW-FE-008.01-01.
## Result
Fixed header and equal search/create height; neutral SobranoCard list layout and overlapping ContactFaces with real profile and accepted inbox members; actual avatars decoded from `avatar_png`, initials fallback for missing avatar. Invitation retry appears only on GET error. Native screenshot and fixture verification are recorded in TASK-FE-008.02.
