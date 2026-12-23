---
id: REVIEW-FE-013.01-01
task_ids: [TASK-FE-013.01, TASK-FE-013.02]
reviewer: /root/review_profile
status: complete
---
## Scope and baseline
Independent read-only review of the redesign against ../redesign/profile-before-20261222. Reviewed Profile screen, shared input configuration, shell header, particle engine, API and focused tests. Re-review inspected native screenshots.

## Findings and remediation
- P2, `profile_screen.dart` Edit name: initial dialog diverged from Rename Workspace's pill field and vertically stacked actions. Fixed by reusing monochrome SobranoButton and adding opt-in maxLength to SobranoField, preserving defaults for other callers. Re-reviewed PASS.
- P2, `profile_screen.dart` account dialogs: stale name/password dialog on session change. Fixed common dialog session listeners and validated owner/current route before submit completion. Re-reviewed PASS. Original photo crop flow keeps guarded owner persistence.
- P2, `profile_screen.dart` password fields: default font fell back to app theme. Fixed explicit Manrope. Re-reviewed PASS.
- P2, `profile_test.dart` avatar validation: initial API-only test skipped file selection and crop. Added platform channel fixture with real local PNG, confirmation, 256×256 crop header, PUT, displayed image and DELETE fallback. Re-reviewed PASS.
- P2, `profile_test.dart` reload: awaiting request directly in fake async caused hang. Pumped instead and checked fresh GET; test PASS.

## Independent conclusion
No open P0–P2 code findings. Exact assembled source geometry is preserved. Analytical exclusion and sampled full-cycle regressions clear both protected circles. Existing shared profile provider and verified-user backend handlers are reused. Header opacity derives from existing tab motion. Native captures are correctly laid out with no overlap. Full live user-account persistence and physical device smoke have not been performed. One existing host test timed out both before and after the task. User acceptance pending.
