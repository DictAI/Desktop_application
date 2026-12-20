---
id: "TASK-FE-002.30"
plan: "PLAN-FE-002"
title: "Добавить API и состояния подтверждения email"
status: "review"
owner: "/root"
depends_on: ["TASK-FE-002.29"]
scope: ["lib/features/auth/data/auth_api.dart", "lib/features/auth/data/dto/email_activation_dto.dart", "lib/features/auth/presentation/auth_notifier.dart", "lib/core/network/auth_interceptor.dart", "test/features/auth/auth_api_test.dart", "test/features/auth/email_activation_notifier_test.dart", "test/core/network/storage_interceptor_test.dart", "lib/core/error/app_exception.dart", "lib/core/storage/secure_storage.dart", "test/features/auth/session_navigation_test.dart"]
planned_paths: ["lib/features/auth/data/dto/email_activation_dto.dart", "test/features/auth/email_activation_notifier_test.dart"]
---

# TASK-FE-002.30: API и состояния подтверждения email

## Goal

Публичные activation-операции через общий Dio без создания сессии; отдельные
pending context, deadlines и безопасное восстановление.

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

- [x] Register/resend 202 parse challenge, verify 200 требует status=verified;
  некорректный JSON не принимается. Code string сохраняет ведущие нули.
- [x] Register/verify/resend не сохраняют JWT и не запускают login. Только
  login 403/email_unverified предлагает pending recovery; 401 остаётся обычным отказом.
- [x] 400/409/429/503/empty body/network обработаны безопасно; при неопределённом
  результате нет автоматического повтора, есть явные Sign In/resend.
- [x] Verify/resend взаимно исключены, сроки вычисляются по clock/deadlines;
  Retry-After numeric/date/fallback и отдельные ограничения verify/resend.
- [x] Resend сохраняет verify budget, ошибки сохраняют reference/TTL; поздние
  ответы после cancel/dispose не применяются. Password/code не хранятся и не логируются.
- [x] Public allowlist не отправляет stale Bearer, не запускает logout/refresh/replay.
- [x] Выбранная пользователем гонка OS credential write исправлена и покрыта
  blocking-store tests; rollback сохраняет новую сессию и предшествующий локальный отзыв JWT.
- [x] Финальный независимый review полного diff .31-01: новых findings нет,
  оба P2 .30-01/.30-02 закрыты; reviewer повторил 38 host tests, PASS.
- [ ] Стандартные flutter analyze/test завершились успешно в разрешённой среде.
  Сейчас блокированы системными permissions; альтернативные результаты выделены отдельно.

## Implementation notes

Точные изменённые файлы — scope frontmatter. Новые DTO/test — planned_paths.
SecureStorage включён по явному выбору владельцем finding .30-01: сохранение
login/rollback выполняются внутри существующей очереди. Delta .30-02 выявил
suppression edge в этом rollback; исправлен в рамках выбранной гонки, добавлен test.
Storage schema/dependencies/Keychain policy не изменены. Общий error subtype
AuthFailure добавлен в sealed taxonomy, безопасные feature messages остаются в AuthApi.

## Verification

Cwd: /Users/verliiar/web_dict_ai. Flutter 3.50.1 / Dart 3.14.0, macOS.
Подробная матрица команд и результаты: [EMAIL_ACTIVATION.ru.md](../../testing/EMAIL_ACTIVATION.ru.md).

| Command / scenario | Actual | Status | Limitation |
|---|---|---|---|
| Host suites AuthApi/AuthNotifier/session/interceptor/storage | 17/19/17/2/12 PASS; all-host 865 PASS, 1 socket environment FAIL | PASS targeted | Альтернативный runner, не flutter test PASS |
| dart analyze lib test | 0 errors/warnings; SDK deprecation info | PASS direct | flutter analyze отдельно ограничен telemetry |
| flutter analyze --no-pub | Telemetry file write denied | FAIL environment | Стандартный analyzer не завершён |
| flutter test --no-pub | localhost bind denied | FAIL environment | Тесты не загружаются обычным runner |
| Независимые .30-01/.30-02/.31-01 | Оба P2 закрыты, новых findings нет, reviewer 38/38 PASS | PASS | Native/server/device не проверены |

## Result

Реализация API/state и fixture evidence готовы. Сценарий независим от auth session;
существующие refresh/logout/delete/password проходят целевую регрессию. Финальный
review/evidence сохранены в .31-01. Backend/mail/device NOT RUN. Status review,
не verified и не accepted. Commit/push/deployment не выполнялись.
