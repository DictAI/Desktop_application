---
id: TASK-FE-005.06
plan: PLAN-FE-005
title: Fill the logo field using existing strokes
status: review
owner: /root
depends_on: []
scope:
  - lib/features/auth/presentation/particle_logo.dart
  - test/features/auth/particle_logo_test.dart
planned_paths: []
---
## Goal
Preserve approved radial motion in a local backup, then modify only the expanded distribution and subtle individual trajectories to fill the center without a grid or opposite-sector swaps.
## Acceptance criteria
- [x] Original variant recoverable; no commit.
- [x] Existing strokes fill central, middle and outer regions with majority travelling outward.
- [x] Same 914 strokes, exact assembled geometry and same pulse, pause, duration, scale and color; no opposite-quadrant crossings.
- [x] Targeted regression tests and independent review.
## Verification
PASS: Dart format and direct Dart analysis (0 errors/warnings; 2 pre-existing SDK informational lints). Host Flutter scratch runner with FLUTTER_TEST=true and test assets: 75 repository tests (4 particle motion + 71 auth), plus 1 capture test, 76/76 passed. Earlier exploratory run inadvertently used live binding; one auth timer regression test failed and capture timing differed. Correct automated binding rerun resolves both (no auth changes). 159 actual widget frames at 30 fps: identical assembled hashes 0–31 and 132–158 prove preserved 1.05s hold and 4.4s cycle. Visual review of resting, expansion, peak and contraction frames; all GIF frames decoded. Independent initial and delta review completed, no blocking findings. Physical iPhone not tested.
## Result
Prior variant saved in ../redesign/backups/logo-radial-v1 (source, source geometry, tests, GIF and SHA-256 manifest; restore instructions in README.txt). Particle motion alone was changed; all 914 strokes and geometry remain, with area-sampled interior, diagonal distribution and small tangential arcs. No other production code or backend changes. No commit/push/deploy.
