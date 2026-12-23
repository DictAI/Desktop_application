---
id: TASK-FE-005.05
plan: PLAN-FE-005
title: Radial logo motion without a square grid
status: review
owner: /root
depends_on: []
scope:
  - lib/features/auth/presentation/particle_logo.dart
  - test/features/auth/particle_logo_test.dart
planned_paths:
  - test/features/auth/particle_logo_test.dart
---
## Goal
Only change logo trajectories; preserve size, source geometry, colors, stroke count and thickness. Start and end assembled, no expanded hold.
## Acceptance criteria
- [x] Every stroke follows its own logo coordinates and remains in its spatial quadrant.
- [x] Expansion is roughly square, irregular, smoothly reversible and without a stationary field.
- [x] Exact original geometry at rest and seamless loop; reduced motion renders assembled.
- [x] Full-cycle capture and targeted checks.
## Verification
PASS: 74 targeted Flutter repository tests (3 new trajectory tests plus 71 auth tests); 1 additional capture test (75/75 total) via scratch host Flutter runner. Direct Dart analysis: no errors/warnings; two existing informational SDK lints. Rendered 159 frames at 30 fps (5.3 s including one complete 4.4 s cycle). Independent source and rendered-frame review: no blocking findings. QuickTime MOV metadata, sample table and all 159 JPEG payloads verified; all JPEG and GIF frames decoded individually. Native movie decoding and physical iPhone playback unavailable in this sandbox.
## Result
No other design, backend or release changes.
