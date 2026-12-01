---
id: "TASK-FE-002.31"
plan: "PLAN-FE-002"
title: "Добавить экран активации кодом из письма и проверить полный сценарий"
status: "draft"
owner: "/root"
depends_on: ["TASK-FE-002.30"]
scope: ["lib/features/auth/presentation/login_screen.dart", "lib/features/auth/presentation/email_activation_screen.dart", "lib/core/router/app_router.dart", "lib/core/router/auth_listenable.dart", "test/features/auth/email_activation_screen_test.dart", "test/features/auth/ios_login_layout_test.dart", "test/features/auth/session_navigation_test.dart", "test/core/router/ios_navigation_test.dart", "docs/testing/EMAIL_ACTIVATION.ru.md"]
planned_paths: ["lib/features/auth/presentation/email_activation_screen.dart", "test/features/auth/email_activation_screen_test.dart", "docs/testing/EMAIL_ACTIVATION.ru.md"]
---

# TASK-FE-002.31: Добавить экран активации кодом из письма и проверить полный сценарий

## Goal

После регистрации пользователь вводит код из письма на отдельном экране Sobrano,
активирует аккаунт и входит в приложение. Полный сценарий подтверждён тестами и
реальной почтой на тестовом стенде.

## Context

Серверные работы — отдельные backend TASK-002.47/.48/.49 в sobrano_backend;
эта карточка меняет только Flutter-клиент. .29 проверяет готовность их контракта.

[API/state](TASK-FE-002.30.md) и транзитивно [серверный контракт](TASK-FE-002.29.md)
должны пройти обязательные checks и независимые review. Сейчас redirect допускает
без сессии только /login; success регистрации переключает вкладку на Sign In.
Все подписи нового экрана на английском, существующий стиль Manrope/тёмная тема/
стеклянные поля сохраняется. Поручение пользователя разрешает планирование.

## Acceptance criteria

- [ ] После регистрации открыт экран с адресом получателя, полем кода,
  действиями Verify email, Resend code и Back to sign in. Email отображается
  из pending-контекста, пароль/код не передаются в route URL. Ошибки и сообщения
  доставки соответствуют реальному результату сервера.
- [ ] Формат/длина кода берутся из .29; на iPhone работают клавиатура,
  вставка и oneTimeCode autofill, отправка из клавиатуры. На ширине 320 px,
  при крупном тексте и открытой клавиатуре действия доступны; есть loading,
  английские accessible labels и понятная ошибка у поля.
- [ ] Resend показывает оставшееся ожидание, блокируется во время запроса
  и лимита, предлагает восстановление при ошибке почты/сети. Неверный и истёкший
  код, исчерпанные попытки и повторная активация обработаны по .29/.30.
- [ ] GoRouter допускает активацию без JWT только с корректным pending-контекстом;
  прямой переход без него возвращает на Sign In. Pending не открывает Record,
  Workspaces или Results через UI/прямые routes. Back/отмена очищают контекст,
  поздние ответы не возвращают отменённый экран. AuthListenable обновляет redirects.
- [ ] Успешное подтверждение показывает успех и возвращает на Sign In с email;
  вход после этого открывает Record. Попытка входа до подтверждения позволяет
  продолжить активацию по подтверждённому серверному ответу. После перезапуска
  приложения пользователь может безопасно возобновить сценарий по .29.
- [ ] Регрессия: вход/выход активированного пользователя, session expiration/401,
  refresh и смена сессии; никакой доступ до активации не появляется.
- [ ] Widget/router tests, format/analyze, iOS simulator build и smoke на iPhone
  выполнены; отдельно документирован E2E регистрации → реальное письмо → неверный
  код → resend → новый код → подтверждение → вход на HTTPS тестовом backend.
  Старый код после resend, replay, expiration и лимиты также проверены по .29.
- [ ] Независимый review полного diff и evidence завершён. Недоступные device,
  mail или backend проверки отмечены NOT RUN/blocker, не заменены fixtures PASS.

## Implementation notes

Один writer router/login/screen; .30 заморожена на время этой задачи. Переиспользовать
существующие providers и state, не добавлять запросы в build. Сценарии ручных
проверок и обезличенное evidence записать в docs/testing/EMAIL_ACTIVATION.ru.md.
Почтовый сервис, production deployment и App Store публикация в scope не входят.

## Verification

| Command / scenario | Cwd / environment | Expected | Actual | Status | Limitation |
|---|---|---|---|---|---|
| `dart format --output=none --set-exit-if-changed <изменённые Dart paths из scope>`; `flutter analyze --no-pub` | Корень frontend / совместимый SDK | Формат и анализ без новых ошибок | Нет | NOT RUN | План; уточнить конечные paths |
| `flutter test --no-pub test/features/auth/email_activation_screen_test.dart test/features/auth/ios_login_layout_test.dart test/features/auth/session_navigation_test.dart test/core/router/ios_navigation_test.dart` | Корень frontend / Flutter host | Ввод, ошибки, resend, navigation/401 regressions | Нет | NOT RUN | Новый widget test — planned path |
| `flutter build ios --simulator --debug --no-pub` | Корень frontend / macOS, Xcode | Успешная сборка | Нет | NOT RUN | Не доказывает физический smoke |
| iPhone + HTTPS backend + реальная тестовая почта | Точные версии в evidence | Полный сценарий и негативные проверки выше | Нет | NOT RUN | Нужны внешние зависимости, без production мутаций |
| Ссылки/пути документа smoke и независимый review | Корень frontend / Git, отдельный reviewer | Полный diff без блокирующих findings | Нет | NOT RUN | Выполняется после реализации |

## Result

2026-12-01: создана карточка по поручению пользователя о добавлении задач.
Выбрано только планирование. Реализация не начата, критерии функциональности
не закрыты, accepted не назначен. Owner /root отвечает за планирование;
перед реализацией подтвердить исполнителя и точные пути. Итог проверки
документов и независимого review хранится в разделе активации PLAN-FE-002.
