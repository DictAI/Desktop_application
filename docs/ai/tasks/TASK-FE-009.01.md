---
id: TASK-FE-009.01
plan: PLAN-FE-009
title: Incoming workspace invitations
status: review
owner: /root
depends_on: []
scope:
  - lib/features/workspace/data/workspace_api.dart
  - lib/features/workspace/presentation/workspaces_screen.dart
  - lib/features/workspace/presentation/incoming_invitations.dart
  - test/features/workspace/workspace_redesign_test.dart
  - test/features/workspace/workspace_api_test.dart
planned_paths:
  - lib/features/workspace/presentation/incoming_invitations.dart
---

## Goal
Pinned Invitations / Your workspaces headers, a fixed-size incoming inbox modal using showSobranoDialog, real sender data and accepted membership cards. Existing workspace cards, owner controls, shell and recording remain unchanged.

## Context
User selected all requested work and explicitly authorized minimal backend API expansion. Existing POST accept/decline/leave and GET inbox are reused. Server decides expiration and membership validity; frontend schedules revalidation with server timestamps.

## Acceptance criteria
- Incoming dialog lists only active pending incoming rows, revalidates on open/resume and scheduled expiry; no outgoing controls.
- Accept and decline wait for server confirmation and prevent duplicate per-ID requests; accepted workspaces visible and leave retained.
- Error states and privacy restrictions preserved; existing design and behavior outside requested scope unchanged.
- Verify and review; no commit, push or release.

## Implementation notes
Pinned Invitations / Your workspaces headers, a fixed-size incoming inbox modal using showSobranoDialog, real sender data and accepted membership cards. Existing workspace cards, owner controls, shell and recording remain unchanged.
Host preview and scoped primary source diff: ../redesign/invitations-preview (outside repositories). The diff uses pre-edit snapshots and does not include unrelated pre-existing modifications; added integration/DTO test assertions are in their files.

## Verification
109/109 focused Flutter host tests PASS including real shell, navigation, small iPhone/large text, server fixtures, failed retrieval/action, GET retry, scrolling, accept/decline/leave, expiry refresh, and reopening while a POST is in flight. Three host-preview PNGs inspected. Dart analyzer: no errors/warnings, existing Material deprecation infos. Native iOS/device not run in this task.

## Result
Independent review: REVIEW-FE-009.01-01. User acceptance pending.
