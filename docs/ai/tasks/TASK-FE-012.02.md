---
id: TASK-FE-012.02
plan: PLAN-FE-012
title: Speaker cards and persistent rename scopes
status: review
owner: /root
depends_on: [TASK-FE-012.01]
scope:
  - lib/features/results/presentation/transcript_view.dart
  - lib/features/results/presentation/speaker_editor.dart
  - test/features/results/ios_transcript_test.dart
  - test/features/results/ios_result_detail_test.dart
planned_paths: []
---
## Acceptance criteria
Canonical identity and stable colors, stable grouping and lazy transcript layout, editable input and actual member selection; confirmed global/segment rename, errors and export; backend only on approval. Independent review.

## Verification
Previous PostgreSQL integration: speaker scopes, revision/canonical identity validation, membership association, persistence, named export, clearing overrides and raw transcript unchanged — PASS. Previous 133 host regression checks passed; final corrected combined scenario PASS (test/features/results/result_redesign_test.dart), including manual names, error recovery, selection, scoped rename, fresh GET after each reopen, named export before/after global rename, stable playback and animation. Analyzer: no errors or warnings; informational lints only. Narrow independent review: no blockers; fresh GET assertion implemented and rerun successfully.
## Known limitation
The shared membership inbox does not provide the full roster to joined users; the selector uses real returned users and membership IDs, without fabricating data. Extending backend roster visibility requires agreement. Full app process restart and live frontend-to-updated-backend combination not verified. No additional backend migration or production code change during continuation.
