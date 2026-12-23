---
id: TASK-FE-005.04
plan: PLAN-FE-005
title: Existing email conflict regression checks
status: review
owner: /root
depends_on: []
scope:
  - test/features/auth/email_activation_screen_test.dart
planned_paths: []
---
## Goal
Verify existing UI conflict handling independent of the submitted valid password, with no design changes.
## Acceptance criteria
- [x] Correct/wrong passwords return the same inline conflict on 409; no OTP, no further request, no pending session; edit clears error.
## Verification
PASS: direct targeted Dart analyze (one existing informational lint; no errors or warnings). PASS: scratch host Flutter test runner, 71 pass / 0 fail including both conflict tests. Independent source review and delta completed.
## Result
Existing frontend production handler already implemented the requested 409 inline field state and reset; only regression coverage needed, design unchanged. No deployment or publication.
