---
id: PLAN-FE-010
title: Workspace detail redesign
status: review
owner: /root
---
## Goal
Redesign actual Workspace detail, preserve recording navigation and share the date-filter control. Audit invitations without backend changes.
## Current state
Workspace opens a focus dialog from owned cards. Legacy direct-route contacts and recording-start remain separate. Membership inbox only exposes accepted members to owner and owner identity to joined member; accepted member emails are omitted. No outbound notification worker in membership creation.
## Tasks
| ID | Title | Status | Dependencies | Owner |
|---|---|---|---|---|
| TASK-FE-010.01 | Redesign detail and navigation | review | none | /root |
## Verification strategy
Scoped format/analyzer and 120/120 host tests passed; final focused guard rerun passed. Independent review and host captures completed. Native iOS simulator unavailable. Backend unchanged; gaps documented in task and preview report.
## Risks and decisions
No backend changes, no invented profile data, preserve legacy contact operations and previous incoming invitation UI. Native simulator availability may constrain evidence.
## Completion
User acceptance required; no commit/push/deploy.
