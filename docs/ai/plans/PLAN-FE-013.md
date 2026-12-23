---
id: PLAN-FE-013
title: Profile redesign
status: review
owner: /root
---
## Goal
Redesign Profile as requested, using real account actions and the approved logo. Preserve authentication, navigation and other screens.
## Selected tasks
| ID | Owner | Status | Outcome |
|---|---|---|---|
| TASK-FE-013.01 | /root | review | Profile composition and account dialogs |
| TASK-FE-013.02 | /root | review | Shared logo configuration, shell header opacity and checks |
## Scope
Frontend only; restore originals from ../redesign/profile-before-20261222. No commit, push or deployment.

## Result and verification
- Profile account actions and shared state verified with scripted API and native fixture; 114/115 host checks passed. The one session navigation timeout reproduced on the original code.
- Native iPhone 17 Pro Simulator captures show both logo phases and three dialogs, 11.2s H.264 video decoded successfully. Backend source/contracts support persistent current-user name/avatar; real account login/restart and physical devices were not exercised.
- Independent review and re-review complete. Evidence and isolated diff: ../redesign/profile-preview-20261222. User acceptance pending.
