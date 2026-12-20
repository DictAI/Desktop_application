---
id: "TASK-FE-002.33"
plan: "PLAN-FE-002"
title: "Единый Verify UI, отмена и вход после подтверждения"
status: "review"
owner: "/root"
depends_on: ["TASK-FE-002.32"]
scope: ["lib/features/auth/presentation/login_screen.dart", "lib/features/auth/presentation/email_activation_screen.dart", "lib/core/router/app_router.dart", "test/features/auth/email_activation_screen_test.dart", "test/features/auth/ios_login_layout_test.dart", "docs/testing/EMAIL_ACTIVATION.ru.md"]
planned_paths: []
---

# TASK-FE-002.33: Verify UI, отмена и вход после подтверждения

## Goal

Единый Sign Up → Verify → Record без повторного ввода credentials, с текущим
Sobrano UI, явной отменой/back, cooldown mm:ss и без cold-start recovery.

## Context

Полный scope явно выбран пользователем 2026-12-05. Backend .51–.53 заменяет
.47–.49; источники docs/email-activation.md + contracts/api/openai.yml, read-only
HEAD8d8afd8. Историческая frontend .29–.31 не выдаётся за текущий контракт.
База frontend — dirty checkout поверх e9530d1; точный snapshot/files/SHA сохранён
в /tmp/sobrano-registration-v2-baseline. Иконка15, профиль, storage и прочие
изменения/удаления пользователя сохранены. Один writer /root, reviewer отдельный.

## Acceptance criteria

- [x] Register202 сам открывает Verify, первый код не требует отдельной кнопки;
  успешный verify сразу открывает Record с JWT, без login/password.
- [x] Иконка email, английские тексты, numeric/paste/leadingzeros/oneTimeCode hint,
  disabled incomplete Verify, existing glass/Manrope/theme. Фокус/удаление штатные.
- [x] Resend mm:ss/deadlines, success очищает code/обновляет challenge/notice;
  failures сохраняют попытку. Resume не отправляет запросов и актуализирует время.
- [x] Cancel и hardware/router back требуют подтверждения, declined сохраняет
  attempt, confirmed отправляет cancel и открывает чистую Sign Up.
- [x] Общий TTL/terminal state очищают memory; cold launch не восстанавливает
  Verify. Новый Sign Up с тем же email отправляет новый intent/key.
- [x] Protected routes до verify недоступны; controller/timer/observer dispose и
  поздний verify после отмены проверены. Убрана email-only recovery кнопка.
- [x] Widget16/login15/router11 PASS в host runner, 320px/крупныйtext/keyboard.
- [x] Полный независимый read-only review интеграции .33-01 завершён без
  новых actionable findings; reviewer повторил61/61host tests PASS.
- [ ] Стандартный Flutter/native/iPhone/реальная почта E2E PASS. Внешние проверки
  не закрываются fixtures, см. матрицу и ручной checklist.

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
