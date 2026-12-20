---
id: TASK-FE-002.34
plan: PLAN-FE-002
title: "Ожидание серверного удаления аккаунта"
status: review
owner: /root
depends_on: []
scope:
  - "docs/ai/reviews/REVIEW-FE-002.34-02.md"
  - "docs/testing/DELETION_CLEANUP.ru.md"
  - "docs/ai/reviews/DIFF-FE-002.34-35.patch"
  - "docs/ai/reviews/REVIEW-FE-002.34-01.md"
  - "test/support/deletion_fixtures.dart"
  - "lib/core/network/deletion_wait.dart"
  - "lib/core/network/auth_interceptor.dart"
  - "lib/core/storage/secure_storage.dart"
  - "lib/features/auth/data/auth_api.dart"
  - "lib/features/auth/presentation/auth_notifier.dart"
  - "lib/features/auth/presentation/profile_notifier.dart"
  - "lib/features/auth/presentation/profile_screen.dart"
  - "test/features/auth/profile_test.dart"
  - "test/features/auth/deletion_pending_test.dart"
  - "test/core/network/deletion_wait_test.dart"
  - "docs/ai/tasks/TASK-FE-002.34.md"
planned_paths:
  - "docs/ai/reviews/REVIEW-FE-002.34-02.md"
  - "docs/testing/DELETION_CLEANUP.ru.md"
  - "docs/ai/reviews/DIFF-FE-002.34-35.patch"
  - "docs/ai/reviews/REVIEW-FE-002.34-01.md"
  - "test/support/deletion_fixtures.dart"
  - "lib/core/network/deletion_wait.dart"
  - "test/features/auth/deletion_pending_test.dart"
  - "test/core/network/deletion_wait_test.dart"
  - "docs/ai/tasks/TASK-FE-002.34.md"
---

# TASK-FE-002.34: Ожидание серверного удаления аккаунта

## Goal

Точный pending/confirmed контракт DELETE, конечное автоматическое ожидание,
ручная проверка и отсутствие локальной очистки до подтверждения сервера.

## Context

Полный scope выбран пользователем 2026-12-07. Backend sobrano_backend только
read-only: account_handler.go, delete_workspace_handler.go, error_handling.go.
Аккаунт: 503 code=account_deletion_pending, fallback Retry-After 1s;
Workspace: 503 error=workspace_cleanup_pending, fallback 5s. Только 200 с точным
status=deleted / message=workspace deleted successfully означает успех.
Предыдущие .25/.32/.33 сохраняются. Baseline /tmp/sobrano-deletion-baseline.
.34/.35 — единый выбранный integration scope; запись последовательно одним /root,
общая bounded-wait утилита принадлежит .34. Нет backend, регистрации, дизайна,
зависимостей, платформенных изменений, commit/push.

## Acceptance criteria

- [x] Exact pending → повтор того же DELETE без параллельных запросов и ложных ошибок сервиса.
- [x] Retry-After, автоматический предел 2 минуты и ручная проверка; dispose/session fencing.
- [x] Только точное подтверждение инициирует локальную очистку/обновление и навигацию.
- [x] HTTP 401/404/другие 503, неверные 2xx и потеря ответа не считаются успехом.
- [x] Unit/widget fixtures проверяют ожидание, гонки, lifecycle и сохранность других данных.
- [x] Выбранные Dart files отформатированы; direct analyzer и настоящий host suite PASS.
- [ ] Стандартные flutter analyze/test PASS (CLI ограничен auto-review; не выдавать host runner за CLI).
- [x] Независимое read-only review проведено; F01–F04 исправлены и проверены reviewer, финальный delta завершён, открытых findings нет.

## Implementation notes

Shared wait использует deadline и отменяемые timers/CancelToken, не запросы из build.
Две минуты включают сетевые запросы; ручной повтор начинает новое ограниченное окно.
Прекращение UI-ожидания не отменяет серверное удаление. Обычная сетевая ошибка
останавливает автоожидание и предлагает ручную проверку. Credential привязан к
исходной операции; CAS удаления защищает новую сессию. Регистрация не меняется.

## Verification

Cwd /Users/verliiar/web_dict_ai. Flutter 3.50.1 / Dart 3.14.0, macOS;
подготовленная копия того же SDK /tmp/sobrano-flutter-sdk. Dependencies/lock unchanged.

| Command / scenario | Cwd / environment | Expected | Actual | Status | Limitation |
|---|---|---|---|---|---|
| `dart format --output=none --set-exit-if-changed <19 changed Dart paths>` | frontend, pinned Dart | no changes | 19 files, 0 changed, exit0 | PASS | Три исходно неформатированных unrelated файла сохранены |
| `dart analyze lib test` | frontend, pinned Dart | no errors/warnings | exit0, 0 errors/warnings, 48 Material SDK info | PASS | Не Flutter CLI |
| `flutter --suppress-analytics analyze --no-pub` | frontend, same SDK | standard analyzer | автоматический review отклонил обращение tool к cloud metadata endpoint | FAIL | environment/security; обход не выполнялся |
| `flutter test` CLI | frontend | standard suite | Не запускалось после блокировки Flutter CLI | NOT RUN | Безопасный host runner отдельно ниже |
| `python3 /tmp/sobrano-deletion-all-host/run_suites.py` + affected reruns `.../sobrano-deletion-final-target/run_suites.py` | frontend, local engine/test_api; no network | настоящие unit/widget declarations | 54 suites, итог 950 PASS / 0 FAIL | PASS | Full initial 941/8; после fixes 6 affected suites повторены: 93/0. Это не standard flutter test CLI |
| `git diff --check`, dirty baseline / scopes / links | frontend | сохранность unrelated scope | PASS, изолированный diff к baseline | PASS | Не git HEAD diff: там есть предыдущая регистрация/icon |
| Device/server E2E | реальные disposable account/workspaces | cleanup confirmed | Не выполнялось | NOT RUN | Нет предоставленных тестовых данных; реальные данные не удалялись |

## Result

Строгий DELETE контракт реализован, pending не запускает очистку. Две минуты
автоожидания и ручной повтор, serial/busy guard, Retry-After и session fences.
Account: cleanup только после acknowledgement, credential CAS сохраняет новую
сессию; keychain failure fail-closed с возможностью нового входа. Workspace:
точечное удаление из списка, record selection reset (активная операция сохранена),
закрытие details и refresh существующей Results library. Close deletion check
освобождает UI без объявления серверной операции отменённой.

Полный список файлов, сценарии и матрица: [DELETION_CLEANUP.ru.md](../../testing/DELETION_CLEANUP.ru.md).
Diff: [DIFF-FE-002.34-35.patch](../reviews/DIFF-FE-002.34-35.patch), к исходному dirty snapshot.
Независимый reviewer /root/deletion_review нашёл F01–F04 P2; исправлены с
регрессиями. [Initial report](../reviews/REVIEW-FE-002.34-01.md);
[финальный delta](../reviews/REVIEW-FE-002.34-02.md) — завершён, открытых findings нет.
Стандартные Flutter CLI checks и device/server smoke остаются ограничениями.
Status review, не verified/accepted. Commit/push/deploy не выполнялись.
