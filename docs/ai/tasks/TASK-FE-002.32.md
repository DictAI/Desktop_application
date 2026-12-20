---
id: "TASK-FE-002.32"
plan: "PLAN-FE-002"
title: "API и жизненный цикл временной регистрации"
status: "review"
owner: "/root"
depends_on: []
scope: ["lib/features/auth/data/auth_api.dart", "lib/features/auth/data/dto/email_activation_dto.dart", "lib/features/auth/presentation/auth_notifier.dart", "lib/core/network/auth_interceptor.dart", "test/features/auth/auth_api_test.dart", "test/features/auth/email_activation_notifier_test.dart", "test/features/auth/session_navigation_test.dart", "test/support/registration_fixtures.dart", "docs/ai/research/EMAIL_ACTIVATION_CONTRACT.ru.md"]
planned_paths: ["test/support/registration_fixtures.dart"]
---

# TASK-FE-002.32: API и жизненный цикл временной регистрации

## Goal

Безопасная временная регистрация: Idempotency-Key/capability, bounded RAM state,
server cancellation/expiry и guarded JWT publication только после verify.

## Context

Полный scope явно выбран пользователем 2026-12-05. Backend .51–.53 заменяет
.47–.49; источники docs/email-activation.md + contracts/api/openai.yml, read-only
HEAD8d8afd8. Историческая frontend .29–.31 не выдаётся за текущий контракт.
База frontend — dirty checkout поверх e9530d1; точный snapshot/files/SHA сохранён
в /tmp/sobrano-registration-v2-baseline. Иконка15, профиль, storage и прочие
изменения/удаления пользователя сохранены. Один writer /root, reviewer отдельный.

## Acceptance criteria

- [x] Register: случайный UUID на intent, exact key при network retry/429;
  terminal410 очищает старый intent, новый явный старт создаёт новый ключ.
- [x] Verify/resend/cancel имеют capability-only JSON; verified DTO требует
  status/token/token_type=Bearer; public requests не отправляют старый user Bearer.
- [x] Attempt/capability/password/code не записываются в storage. Пароль retry
  только RAM до исхода/отмены/смены credentials; после202 не нужен и очищается.
- [x] Общий deadline не продлевается при resend. Error400/code_expired остаётся
  внутри попытки; terminal410/invalid/completed очищает её с правильным re-entry.
- [x] Cancel/late register/verify/resend, двойные запросы, expiry/dispose и OS
  credential write защищены. Существующий serialized rollback/suppression не изменён.
- [x] Новые unit fixtures и прежняя storage/session регрессия проходят host runner.
- [x] Независимые .32-01/.32-02: дваP2 исправлены, новых findings нет, reviewer45PASS.
- [ ] Стандартные flutter analyze/test/native build и реальные server/mail/device
  проверки завершились PASS. Сейчас environment blockers / NOT RUN, см. матрицу.

## Implementation notes

Точные files/planned_paths — frontmatter. .32 владеет API/state/unit/shared fixtures,
.33 использует fixtures на чтение и меняет UI/router/widget tests. Существующая
архитектура Provider/StateNotifier/Dio/GoRouter/SecureStorage сохранена; новых
зависимостей, платформенных permissions, SDK/lock changes нет. Никаких запросов
из build/background; никакого обещания доставки202. No force-quit callback contract.
Storage.saveSessionIfCurrent не изменён, его rollback/suppression используются
при verify и проверены новыми OS-write races вместе с прежними login tests.

## Verification

Cwd /Users/verliiar/web_dict_ai. macOS, Flutter3.50.1/Dart3.14.0, прежняя writable
копия SDK той же версии. Полная матрица/команды/ограничения:
[EMAIL_ACTIVATION.ru.md](../../testing/EMAIL_ACTIVATION.ru.md).

| Command / scenario | Actual | Status | Limitation |
|---|---|---|---|
| `dart format --output=none --set-exit-if-changed` 13 changed Dart paths | 0 changes | PASS | Source formatting |
| Direct `dart analyze lib test` | 0 errors/warnings, 46 SDK deprecation info | PASS direct | Не wrapper Flutter |
| `flutter analyze --no-pub` | analysis-server telemetry write denied | FAIL environment | Стандартная проверка не завершена |
| `flutter test --no-pub` | localhost bind denied, 51files не загружаются | FAIL environment | Обычным runner тесты не выполнены |
| Host suite API/state/storage/session | 19/45/12/17 PASS | PASS | HTTP fixtures/controlled clocks |
| Host widget/login/router | 16/15/11 PASS | PASS | Native IO заменён на fake boundary |
| Full host51 suites, включая isolated widget rerun | 900PASS /1localhost environment FAIL | Частичный PASS | Existing loopback redirect socket test blocked |
| `flutter build ios --simulator --debug --no-pub` | CoreSimulator/SwiftPM/clang permissions | FAIL environment | Native binary не собран |
| Реальный server/DB/Gmail/iPhone | Не запускались | NOT RUN | Нужен тестовый ящик и устройство |
| Independent read-only review .32-01/.32-02/.33-01 | ОбаP2 закрыты, новых findings нет; reviewer61/61PASS | PASS | Native/server/device не проверены |

## Result

Выбранный функционал реализован; source/test/doc diff сохраняется в
[DIFF-FE-002.32-33.patch](../reviews/DIFF-FE-002.32-33.patch). Полная проверка51
suites после обновления fixture системного Back использует отдельный свежий
widget rerun16PASS; прежний timeout тестовой фикстуры не скрыт в runbook.
Стандартные Flutter/native/realE2E ограничения остаются открытыми.
Status review, не verified/accepted. Commit/push/deployment не выполнялись.
