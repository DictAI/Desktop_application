---
id: PLAN-FE-012
title: Recording result redesign and speaker labels
status: review
owner: /root
---
## Goal
Fixed result page, gradient playback control, interactive Summary/Transcript switch, actual sharing, editable transcript speaker cards and persisted recording/segment names. Preserve source routes and other screens.
## Task graph
| ID | Owner | Status | Outcome |
|---|---|---|---|
| TASK-FE-012.01 | /root | review | Fixed result layout, audio player, share and section gestures |
| TASK-FE-012.02 | /root | review | Speaker cards/editor, real members, persistent scopes and focused verification |
## Scope
Frontend source backup at ../redesign/recording-result-before-20261222. Backend change plan is separate and requires explicit approval.

## Continuation and verification (2026-12-22)
- Preserved preceding implementation; no production frontend or backend code changed during continuation.
- Previous host regression run: 133 passed, one new combined scenario timed out. The timeout was caused by asynchronous test setup; fixed only the test and its lazy-list assertions, extended fresh GET and export checks. Final targeted scenario: 1/1 PASS. Combined distinct checks: 134 passed across the two runs.
- Previous temporary PostgreSQL integration and results-service tests passed; backend unchanged, no repeat broad review. Native simulator fixture capture passed; not an end-to-end live backend connection.
- Partial requirement: membership inbox returns the full active member roster to the owner, but joined users receive their own invitation/acceptance rather than the whole roster. Existing member IDs are preserved wherever available; extending server roster access is outside the already approved scope.
- Not verified: simultaneous live Flutter-to-updated-backend session, full process restart on physical iPhone. No other confirmed missing requirements; user acceptance pending.
- Evidence: ../redesign/recording-result-resume-evidence; captures: ../redesign/recording-result-delivery; continuation backup: ../redesign/recording-result-resume-before-20261222.
