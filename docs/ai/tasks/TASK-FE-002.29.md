---
id: "TASK-FE-002.29"
plan: "PLAN-FE-002"
title: "Зафиксировать клиентский контракт готового API активации email"
status: "draft"
owner: "/root"
depends_on: []
scope: ["docs/ai/research/EMAIL_ACTIVATION_CONTRACT.ru.md"]
planned_paths: ["docs/ai/research/EMAIL_ACTIVATION_CONTRACT.ru.md"]
backend_dependencies: ["TASK-002.47", "TASK-002.48", "TASK-002.49"]
---

# TASK-FE-002.29: Клиентский контракт готового API активации email

## Goal

Подготовить frontend-документ проверенного серверного контракта для .30/.31.
Разработку модели кодов, доставку писем и серверную блокировку выполняют отдельные
backend TASK-002.47, TASK-002.48, TASK-002.49 в sobrano_backend.

## Context

Поручение пользователя: раздельные frontend/backend-задачи. Созданные ранее FE ID
сохранены. Backend ID указаны как внешние зависимости, не как локальные depends_on.
Backend-карточки подготовлены отдельным пакетом для переноса: запись в исходную
backend-папку недоступна, ID окончательно проверить при переносе.

Frontend `3292041`: register ожидает message/200, success возвращает на Sign In;
verify/resend/pending отсутствуют. Backend source baseline `377ed6b` изучен
read-only. Наличие RequireActive у login/refresh не доказывает email verification.

## Acceptance criteria

- [ ] Backend .47/.48/.49 завершены с checks/review и evidence реальной почты
  на HTTPS тестовом стенде; зафиксированы точные версии. До этого .30/.31
  заблокированы для интеграции, соседний backend автоматически не реализуется.
- [ ] В EMAIL_ACTIVATION_CONTRACT.ru.md записаны реальные register/verify/resend/
  login paths/methods, DTO/HTTP/error codes, признак pending, формат/TTL кода,
  лимиты/Retry-After и поведение повторных/неопределённых ответов.
- [ ] Описаны клиентские переходы: Sign Up → ожидание кода → подтверждение →
  Sign In; вход до активации, resend, истечение, отказ почты и restart recovery.
  Пароль и код не сохраняются для автологина и не передаются в route URL.
- [ ] Решения backend по existing accounts/JWT и блокировке pending не
  подменены клиентской проверкой. Неизвестные контракты явно отмечены как blocker.
- [ ] Ссылки/пути/примеры DTO проверены, независимый review документа завершён.

## Implementation notes

Единственный write scope — новый frontend-документ контракта, указанный выше.
Backend code, SMTP, миграции и deployment в эту FE-задачу не входят. Не выдумывать
числовые лимиты или endpoints, не сохранять credentials и реальные коды в evidence.

## Verification

| Command / scenario | Cwd / environment | Expected | Actual | Status | Limitation |
|---|---|---|---|---|---|
| Сверка готового OpenAPI и backend evidence .47/.48/.49 | frontend + backend read-only, SHA | Проверенный клиентский контракт | Нет | NOT RUN | Backend ещё не реализован |
| Ссылки/DTO/scopes и независимый review | Корень frontend | Корректный документ контракта | Нет | NOT RUN | Будущий документ, planned_path |

## Result

Подготовлена draft-карточка только frontend scope. Backend-требования перенесены
в отдельные backend .47–.49 в пакете. Реализация не выбрана, accepted не назначен.
Проверки текущего planning diff — в PLAN-FE-002 и REVIEW-FE-002.29-02.
