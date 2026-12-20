---
id: "TASK-FE-002.29"
plan: "PLAN-FE-002"
title: "Зафиксировать клиентский контракт готового API активации email"
status: "review"
owner: "/root"
depends_on: []
scope: ["docs/ai/research/EMAIL_ACTIVATION_CONTRACT.ru.md"]
planned_paths: ["docs/ai/research/EMAIL_ACTIVATION_CONTRACT.ru.md"]
backend_dependencies: ["TASK-002.47", "TASK-002.48", "TASK-002.49"]
---

# TASK-FE-002.29: Проверенный клиентский контракт email activation

## Goal

Зафиксировать точный потребляемый контракт для API/state/UI без изменений backend.

## Context

2026-12-05 пользователь явно выбрал весь scope .29–.31: реализация по локальному
контракту backend TASK-002.47–49, проверки и независимый read-only review.
Frontend baseline e9530d19c87ce23b6bc16512613b002eefa6c446; backend baseline
570068fbb04ad07e5f9e0bce4f97b0753e7e492f + локальный uncommitted контракт,
только чтение docs/email-activation.md
и contracts/api/openai.yml. Backend/SMTP/secrets/deployment не изменяются.
Исходные .DS_Store, Xcode project и untracked DIFF-FE-002.25.patch сохранены
(checksums PASS). Задачи не дублируются; прежний draft был только планированием.
Текущее поручение разрешает fixtures до deployment; реальная почта и E2E
не подменяются локальными проверками. Один writer /root, reviewer /root/activation_review.

## Acceptance criteria

- [x] Сверены paths/body/status register/verify/resend/login/refresh/change-email.
- [x] Описаны opaque challenge, шестизначный string code, TTL/cooldown из ответа,
  Retry-After/fallback, generic 409/resend, ошибки и отсутствие JWT у activation.
- [x] Описаны Sign Up → Verify → Sign In, restart recovery, ambiguous failures,
  existing users и серверная authority.
- [x] Документ проверен независимо, REVIEW-FE-002.29-03 без findings.
- [ ] Реальные backend/mail/HTTPS E2E подтверждены перед интеграционной приёмкой.
  NOT RUN: новый backend ещё не deployed. Это не blocker fixture-реализации.

## Implementation notes

Единственный продуктовый документ: docs/ai/research/EMAIL_ACTIVATION_CONTRACT.ru.md.
Числовые окна/квоты сервера не hardcode в UI; пароль 8–72 UTF-8 bytes.

## Verification

| Command / scenario | Cwd / environment | Actual | Status | Limitation |
|---|---|---|---|---|
| Сверка локальных email-activation.md + openai.yml, backend HEAD 570068f + working tree | frontend / macOS, read-only backend | Paths/JSON/status/errors согласованы | PASS | Не runtime |
| Независимый review .29-03 | /root/activation_review | Actionable findings отсутствуют | PASS | Документ/организационные записи |
| Реальная почта и backend E2E | HTTPS staging | Не запускались | NOT RUN | Backend не развёрнут |

## Result

Контракт сохранён, зависимости .30/.31 используют документ и текущий локальный
backend. Status review; accepted не назначен. Интеграционная приёмка ограничена
внешними проверками; документация не является доказательством работы сервера.
