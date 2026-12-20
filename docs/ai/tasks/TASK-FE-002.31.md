---
id: "TASK-FE-002.31"
plan: "PLAN-FE-002"
title: "Добавить экран активации кодом из письма и проверить полный сценарий"
status: "review"
owner: "/root"
depends_on: ["TASK-FE-002.30"]
scope: ["lib/features/auth/presentation/login_screen.dart", "lib/features/auth/presentation/email_activation_screen.dart", "lib/core/router/app_router.dart", "lib/core/router/auth_listenable.dart", "test/features/auth/email_activation_screen_test.dart", "test/features/auth/ios_login_layout_test.dart", "test/core/router/ios_navigation_test.dart", "docs/testing/EMAIL_ACTIVATION.ru.md", "lib/features/auth/presentation/profile_screen.dart", "lib/core/theme/glass_widgets.dart", "test/features/auth/profile_test.dart"]
planned_paths: ["lib/features/auth/presentation/email_activation_screen.dart", "test/features/auth/email_activation_screen_test.dart", "docs/testing/EMAIL_ACTIVATION.ru.md"]
---

# TASK-FE-002.31: Экран подтверждения email и навигация

## Goal

Sobrano Sign Up → Verify your email → Sign In с email; только отдельный успешный
Sign In открывает приложение. Восстановление challenge явным запросом.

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

- [x] После register открывается /verify-email с email/challenge/deadlines в
  памяти, без URL payload; пароль очищается. Generic 409 предлагает Sign In/resend.
- [x] Шесть цифр, paste/leading zeros, numeric keyboard и oneTimeCode hint,
  кнопки Verify email/Resend code/Back to Sign In/Edit email, английские notices.
- [x] Взаимные busy guards, deadline countdown, no resend on build/resume;
  ошибка resend сохраняет code/challenge/TTL, успех очищает code и заменяет challenge.
- [x] После verify state/code очищаются, Sign In заполнен email, успех виден;
  нет JWT/auto-login. Login email_unverified восстанавливается явным resend.
- [x] Pending не открывает защищённые routes, прямой /verify-email без контекста
  идёт на Sign In; уход и dispose fence поздние ответы, timers/observer удаляются.
- [x] Профиль показывает временную недоступность смены email, действия нет;
  409 mapped безопасно, local email не меняется. Пароль/удаление/просмотр сохранены.
- [x] Widget fixtures для 320px, крупного текста, keyboard, navigation/resume,
  stale response и API replacement прошли в host runner.
- [ ] Полный стандартный flutter test/analyze и iOS simulator build PASS.
  Сейчас FAIL environment: localhost/telemetry/CoreSimulator/Xcode caches.
- [ ] Физический iPhone smoke (keyboard/paste/autofill/background) и реальная
  Gmail/HTTPS E2E, invalid/replaced/replayed/expired code и реальные лимиты.
  NOT RUN: новый backend не deployed, физическое устройство не подключалось.
- [x] Независимый финальный read-only review .31-01 завершён без новых findings.

## Implementation notes

Точные write paths — scope, новые screen/test/smoke doc — planned_paths.
Переиспользованы GlassTextField/AuthNotice, добавлены optional autofillHints и
inputFormatters без смены defaults для старых полей. Shared providers/зависимости/
platform permissions/signing не меняются. Existing auth router listenable уже
наблюдает AuthState, отдельные notifications или новый auth store не нужны.
Reduced-motion login не запускает AnimatedSize с zero duration (framework assert).
Историческая последовательность API→UI сохраняется в evidence; финальная
интеграция проверяется совместно, все три задачи явно выбраны одним поручением.

## Verification

Cwd /Users/verliiar/web_dict_ai, macOS, Flutter 3.50.1 / Dart 3.14.0.
Подробные команды и реальный E2E checklist: [EMAIL_ACTIVATION.ru.md](../../testing/EMAIL_ACTIVATION.ru.md).

| Command / scenario | Actual | Status | Limitation |
|---|---|---|---|
| Host activation widget suite | 9/9 PASS | PASS | Fixtures, без реального backend |
| Host login layout/profile/router suites | 15/20/11 PASS | PASS | Regression, не iPhone |
| Полная регрессия всех *_test.dart | 865 PASS / 1 localhost environment FAIL | Частичный PASS | 51 suites, единственный loopback socket недоступен |
| flutter build ios --simulator --debug --no-pub | CoreSimulator unavailable / cache permissions | FAIL environment | Native binary не собран |
| Реальная почта/HTTPS/iPhone | Не запускалось | NOT RUN | Нужен deployed backend + device |
| Независимый финальный review .31-01 | Оба прежних P2 закрыты, новых findings нет | PASS | External checks остаются открыты |

## Result

UI/router/profile реализованы; email/code/session separation проверено fixtures.
Все ограничения и ручной checklist вынесены в docs/testing/EMAIL_ACTIVATION.ru.md.
Полный source/test/doc diff и read-only review сохраняются в docs/ai/reviews.
Status review, непроверенные критерии открыты; accepted не назначен.
Commit/push/deployment не выполнялись.
