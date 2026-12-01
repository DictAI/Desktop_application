---
id: REVIEW-FE-002.29-02
task_ids: [TASK-FE-002.29, TASK-FE-002.30, TASK-FE-002.31]
reviewer: /root/email_split_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.29-02

## Scope

2026-12-01, независимый reviewer: `/root/email_activation_planning_review`,
роль `/root/email_split_review` по назначению координатора в active-plan.
Проверено уточнение пользователя: отдельные группы frontend и backend задач.
База frontend `3292041`, backend source baseline `377ed6b`.

Прочитаны целиком текущие FE TASK-FE-002.29/.30/.31 и добавленные разделы
PLAN-FE-002/active-plan; сопоставлены с предыдущим review .29-01.
Отдельно проверен подготовленный пакет `/tmp/sobrano-backend-email-activation`:
README, BACKEND_ACTIVE_PLAN_ADDITION.md, supplemental
PLAN-002-email-activation.md, draft TASK-002.47/.48/.49.
Прочитаны backend AGENTS.md и TASK_TEMPLATE.md; source claims о SMTP и путях
проверены read-only. Reviewer пишет только этот отчёт.

## Findings

Открытых actionable findings в проверенном разделении задач нет.

Frontend .29 теперь ограничена документом потребляемого серверного контракта,
.30 — API/state/interceptor, .31 — экран/router/tests. Разработка серверной
модели кодов, миграций, почты и enforcement вынесена в BE .47/.48/.49.
В FE зависимости backend записаны отдельно от локального depends_on.

Backend-карточки ещё не находятся в исходном репозитории: пакет предназначен
для переноса, а номера .47–.49 предварительные до повторной проверки коллизий
и регистрации. Это явно отражено в README, плане и Result карточек. Перенос
и окончательная регистрация остаются ограничением результата, не объявлены PASS.

## Verification

Cwd: `/Users/verliiar/sobrano_frontend`, Git и Python 3.

| Command / scenario | Actual | Status | Limitation |
|---|---|---|---|
| `git status --short`; tracked diff плана и реестра; чтение трёх новых FE карточек | Только документы FE; новые tasks draft, реализация не выбрана; baseline review сохранён | PASS | Source/runtime не изменяются |
| Python 3 inline checker: frontmatter шести карточек, local depends_on, external backend refs | ID/status согласованы; BE .47 → .48 → .49, FE .29 → .30 → .31; .29 зависит от готовности всех трёх BE задач | PASS | Предварительные backend IDs не являются резервом в исходном checkout |
| Python 3 inline checker: scopes и локальные Markdown links пакета/FE | FE absent paths в planned_paths; backend scopes существуют либо названы будущими; ссылки supplemental plan/tasks корректны; registry fragment проверен относительно будущего docs/ai | PASS | Backend по местному шаблону допускает service scopes; точные новые paths уточняются до реализации |
| Проверка отсутствия TASK-002.47/.48/.49 в backend tasks | Имена свободны в доступном checkout | PASS | Не проверяет все удалённые ветки; повторная проверка при переносе обязательна |
| `git -C /Users/verliiar/sobrano_backend status --short` | Сохраняются посторонние infra/staging, website, tools и другие untracked изменения; новых activation task files в исходном checkout нет | PASS | Reviewer не имел начальных hashes; неизменность bytes сверяется координатором, не выводится только из status |
| Read-only backend template/source inspection | Service-level scopes соответствуют backend шаблону; notification-service имеет SMTP sender и tests | PASS | Наличие sender не доказывает доставку письма |
| `git diff --check` | Whitespace ошибок tracked diff нет | PASS | Новые файлы дополнительно прочитаны; финальный report/package проверяет координатор |
| Backend tests/migrations/mail E2E; Flutter tests/analyze/build/device | Не запускались | NOT RUN | Только планирование; критерии runtime остаются открытыми |

## Strengths and residual risk

В BE предусмотрены одноразовость/TTL/attempts, атомарность, защита кода,
лимиты/resend, доставка с retry/outbox и recovery, запрет доступа до подтверждения,
существующие аккаунты/JWT и regression account deletion. FE включает pending,
перезапуск, ввод/ошибки/cooldown и защищённую навигацию. Модель/доставка вводятся
до включения обязательной активации, shared scopes выполняются последовательно.

Не подтверждены production/SMTP, доставка и реальный iPhone, новые API и
миграционный дизайн. Backend пакет ещё требуется перенести в разрешённую рабочую
копию и зарегистрировать ID; если номера изменятся, обновить внешние ссылки FE.
Owner backend unassigned допустим для draft, writer назначается перед стартом.
Review не подтверждает сохранность пакета вне временного каталога и не означает,
что задачи уже добавлены в исходный backend репозиторий. Accepted, commit/push,
deployment и реализация этим review не разрешаются.
