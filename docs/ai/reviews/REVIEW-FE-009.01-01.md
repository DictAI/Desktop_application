---
id: REVIEW-FE-009.01-01
task_ids: [TASK-FE-009.01]
reviewer: /root/invitation_review
mode: read-only
status: reviewed
---

## Scope
Pinned Invitations / Your workspaces headers, a fixed-size incoming inbox modal using showSobranoDialog, real sender data and accepted membership cards. Existing workspace cards, owner controls, shell and recording remain unchanged.
Reviewer independently examined source and supplied prioritized findings; no files edited by reviewer.

## Findings and disposition
- P1 repeated POST on dismiss/reopen: fixed via screen-level per-ID action tracker; delayed-response close/reopen widget test passes.
- P1 unverified stale rows after refresh error: hidden, not deleted; show retry and reconcile only from fresh server results.
- P2 previous-session membership retention: joined list uses asData only, not cached values from dependency-driven reload.
- P2 action enabled during expiry refresh: fixed by loading guard and disabled controls during GET.
- P2 compact layout and AX text: tested 320px with long labels and 2x scaling; list reserve and fixed height preserved.
- P3 empty state over last animated row: fixed by delaying empty view through animation duration.
- Backend: recipient-only CASE clauses and existing WHERE/UPDATE authorization reviewed; no blocking issue found. Additional withdrawal assertion added.

## Verification
Author evidence: 109/109 focused Flutter host tests PASS including real shell, navigation, small iPhone/large text, server fixtures, failed retrieval/action, GET retry, scrolling, accept/decline/leave, expiry refresh, and reopening while a POST is in flight. Three host-preview PNGs inspected. Dart analyzer: no errors/warnings, existing Material deprecation infos. Native iOS/device not run in this task.
Reviewer did not run native device or PostgreSQL integration tests. No user acceptance inferred.
