---
id: "TASK-FE-002.30"
plan: "PLAN-FE-002"
title: "Добавить API и состояния подтверждения email"
status: "draft"
owner: "/root"
depends_on: ["TASK-FE-002.29"]
scope: ["lib/features/auth/data/auth_api.dart", "lib/features/auth/data/dto/email_activation_dto.dart", "lib/features/auth/presentation/auth_notifier.dart", "lib/core/network/auth_interceptor.dart", "test/features/auth/auth_api_test.dart", "test/features/auth/email_activation_notifier_test.dart", "test/core/network/storage_interceptor_test.dart"]
planned_paths: ["lib/features/auth/data/dto/email_activation_dto.dart", "test/features/auth/email_activation_notifier_test.dart"]
---

# TASK-FE-002.30: Добавить API и состояния подтверждения email

## Goal

Добавить проверяемое состояние ожидания активации, подтверждение и resend через
общий Dio по подтверждённому контракту .29, без полноценной сессии до активации.

## Context

Серверные работы — отдельные backend TASK-002.47/.48/.49 в sobrano_backend;
эта карточка меняет только Flutter-клиент. .29 проверяет готовность их контракта.

[Контракт и серверная готовность](TASK-FE-002.29.md) — обязательная зависимость.
Сейчас register возвращает void; AuthState не различает pending email,
AuthNotifier использует operation counter и mounted для защиты от поздних ответов.
Новые ошибки активации разбирать внутри auth feature, сохраняя общую семантику
ApiErrorMapper для остальных функций. Перед началом повторно сверить текущие файлы.
Разрешено только создание карточки; реализация не выбрана.

## Acceptance criteria

- [ ] AuthApi/ручные DTO соответствуют проверенному .29: регистрация, verify,
  resend, error codes, сроки и retry limits; некорректный JSON не означает успех.
- [ ] Регистрация и корректно распознанный вход pending-аккаунта переводят
  состояние в ожидание активации. Неизвестный ответ или обычный 401 не считается
  признаком pending. Подтверждение возвращает к Sign In; JWT и пароль не сохраняются
  для автоматического входа. Обычный вход активированного аккаунта продолжает работать.
- [ ] Ошибочный, просроченный, использованный код, исчерпанные попытки,
  rate limit, ошибка почты, network/timeout и повторный запрос имеют определённые
  состояния по контракту. Timeout не объявляется доказательством отказа сервера.
- [ ] Resend имеет серверный cooldown/Retry-After; возврат из background
  пересчитывает оставшееся время по deadline. UI timer не заменяет серверные лимиты.
  Несколько нажатий не создают дублирующих запросов, поздний ответ предыдущего email
  или отменённой операции не меняет новое состояние.
- [ ] Новый публичный auth flow использует общий Dio; точный allowlist
  AuthInterceptor расширен только подтверждёнными публичными paths. Ошибка verify
  не удаляет чужую/новую сессию. Охрана защищённых API и обработка настоящего 401 сохранены.
- [ ] Pending-контекст очищается при отмене/смене email/успешной активации;
  timers/subscriptions завершаются при dispose. Код и пароль не пишутся в логи,
  storage или URL. После перезапуска продолжение идёт по контракту .29.
- [ ] Targeted API/state/interceptor tests, format и analyze пройдены;
  независимый review завершён без блокирующих findings.

## Implementation notes

Один writer последовательно меняет AuthApi, AuthNotifier и AuthInterceptor.
.31 начинает изменения только после checks/review этой задачи. Providers,
общая error taxonomy, зависимости и storage schema не входят в scope; если контракт
требует их изменения, сначала актуализировать scope в рамках выбранной задачи.
Серверные лимиты и признаки pending не выводить из текста пользовательских ошибок.

## Verification

| Command / scenario | Cwd / environment | Expected | Actual | Status | Limitation |
|---|---|---|---|---|---|
| `dart format --output=none --set-exit-if-changed <изменённые Dart paths из scope>` | Корень frontend / совместимый SDK | Формат корректен | Нет | NOT RUN | План; подставить конечный список файлов |
| `flutter analyze --no-pub` | Корень frontend / подготовленные зависимости | Нет новых errors/warnings | Нет | NOT RUN | Реализация не выбрана |
| `flutter test --no-pub test/features/auth/auth_api_test.dart test/features/auth/email_activation_notifier_test.dart test/core/network/storage_interceptor_test.dart` | Корень frontend / Flutter host | Contract fixtures, ошибки, гонки, cooldown, cleanup, 401 | Нет | NOT RUN | Новый тест указан в planned_paths |
| Независимый review полного diff задачи | Отдельный reviewer | Нет открытых блокирующих findings | Нет | NOT RUN | Выполняется после реализации |

## Result

2026-12-01: создана карточка по поручению пользователя о добавлении задач.
Выбрано только планирование. Реализация не начата, критерии функциональности
не закрыты, accepted не назначен. Owner /root отвечает за планирование;
перед реализацией подтвердить исполнителя и точные пути. Итог проверки
документов и независимого review хранится в разделе активации PLAN-FE-002.
