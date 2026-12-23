---
id: PLAN-FE-009
title: Incoming workspace invitations
status: review
owner: /root
---

## Goal
Pinned Invitations / Your workspaces headers, a fixed-size incoming inbox modal using showSobranoDialog, real sender data and accepted membership cards. Existing workspace cards, owner controls, shell and recording remain unchanged.

## Current state
Existing membership inbox and action endpoints are reused. The owner-only workspace API and membership authorization are unchanged. The user expressly approved local frontend/backend scope; no migration or deployment.

## Tasks
| ID | Title | Status | Dependencies | Owner |
|---|---|---|---|---|
| TASK-FE-009.01 | Incoming invitations | review | none | /root |

## Verification strategy and result
109/109 focused Flutter host tests PASS including real shell, navigation, small iPhone/large text, server fixtures, failed retrieval/action, GET retry, scrolling, accept/decline/leave, expiry refresh, and reopening while a POST is in flight. Three host-preview PNGs inspected. Dart analyzer: no errors/warnings, existing Material deprecation infos. Native iOS/device not run in this task.

## Completion
Independent review completed; limitations remain as stated. User acceptance pending. No commit/push/deploy.
