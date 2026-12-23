---
id: PLAN-FE-007
title: Sobrano recording composition and motion
status: review
owner: /root
---
## Goal
User-selected main record screen only and shared navigation edge fade. No auth, tab design, navigation mechanics, backend, dependencies or release changes.
## Current state
Main shell reserves app bar and tab bar. RecordScreen uses shared upload mode controls and a notifier for capture/retry/discard. Preserve wire language and mixed fields.
## Tasks
| ID | Title | Status | Dependencies | Owner | Write scope |
|---|---|---|---|---|---|
| TASK-FE-007.01 | Main record composition and continuous state transitions | review | none | /root | record UI, language setter, targeted tests |
| TASK-FE-007.02 | Navigation edge gradients | review | none | /root | main_shell.dart |
| TASK-FE-007.03 | Lower settings and white upload capsule | review | none | /root | record_screen.dart and focused tests |
## Verification strategy
Host Flutter tests of record states, mode semantics, workspace/import, exit guards and navigation. Capture actual widget screenshots and cycle where supported; native simulator failure recorded separately.
## Risks and decisions
Keep existing finish/discard workflow and stopwatch from recorder state, preserve pending upload UI, reduced motion and scroll fallback. Snapshot outside frontend before editing.
## Completion
Independent review without commit/push/deploy. User accepts separately.

## Result
Host checks: 122 passed, two previously failing workspace tests reproduced unchanged on the isolated pre-task snapshot (11 passed, same 2 failed); additional animation/capture test passed. Independent review complete; no remaining actionable blocker. Native simulator unavailable (CoreSimulator service connection refused); native device capture not exercised. See task results and REVIEW-FE-007.01-01. No accepted status, commit, push or deployment.

TASK-FE-007.03: 52 focused host checks + 1 motion check PASS; independent review complete, current fixture screenshot verified.
