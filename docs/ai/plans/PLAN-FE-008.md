---
id: PLAN-FE-008
title: Workspaces redesign and retained swipe interactions
status: review
owner: /root
---

## Goal
Redesign the existing Workspaces tab, including pinned heading/search/create, a reusable card with confirmed membership data, and bilateral interactive management actions. Retain the existing application chrome, recording screen, authorization, membership flows and workspace detail.

## Current state
The recording selector uses SobranoField, CatalogCard/SobranoCard and ContactFaces. W01 exposes owner workspaces and meeting-contact metadata. The membership inbox exposes actual identities and optional avatars for accepted members of owner workspaces. Personal recording storage is a separate scope. Rename/delete remain owner-only on the server.

## Task graph

| ID | Owner | Status | Outcome |
|---|---|---|---|
| TASK-FE-008.01 | /root | review | Shared visuals, live search, pinned controls, actual members and contextual retry |
| TASK-FE-008.02 | /root | review | Swipe arbitration, existing actions, confirmed removal, retained scroll, tests and captures |

## Verification
Focused host widget/API/navigation tests, static checks, read-only independent review and visual evidence. Native simulator if available. No backend changes, commit, push or deploy.
