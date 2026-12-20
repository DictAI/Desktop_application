# Временная регистрация: клиентские проверки

2026-12-05. Выбранные TASK-FE-002.32/.33, frontend current dirty baseline поверх
e9530d1; backend read-only HEAD 8d8afd8f9ae0bc25f1db761e5b4ae2a6aa426850.
Источники и точный HTTP: [EMAIL_ACTIVATION_CONTRACT.ru.md](../ai/research/EMAIL_ACTIVATION_CONTRACT.ru.md).
Контракт .51–.53 заменяет email-only .47–.49. Исторические результаты первой версии:
REVIEW-FE-002.31-01 и DIFF-FE-002.29-31.patch; не выдавать их за новые runtime checks.

## Реализованный сценарий

Sign Up отправляет credentials + случайный Idempotency-Key UUID. 202 автоматически
открывает Verify your email с иконкой почты, email, шестизначным полем, Verify,
Resend code in mm:ss и Cancel registration. Первый код уже инициирован register;
дополнительной кнопки отправки нет. Пароль очищается после 202 и не используется
в verify. Capability, attempt/challenge IDs, code и retry credentials только RAM.

Verify отправляет capability+challenge+code. При 200 проверяется status/token_type/JWT,
JWT и email записываются через существующую защищённую очередь, затем Record.
Дополнительный login не выполняется. Пока verify не завершён, защищённые routes
недоступны. Guard текущей операции и срока действует и во время OS token write.
Старые login-write/suppression tests сохранены, добавлены verification-write races.

Неполный code не включает Verify; digits/paste/leading zeros/oneTimeCode hint
сохраняются. Таймеры используют deadlines из серверных absolute/remaining данных,
а не количество ticks. Resend принимает только capability и текущий reference;
успех очищает code, меняет challenge, не продлевает общий TTL/verify budget.
После потери resend response тот же reference безопасно восстанавливает current
challenge без нового письма. Register network retry сохраняет key+credentials;
429 не сбрасывает неизвестный intent, terminal410 очищает его перед новым стартом.

Явная кнопка Cancel, system back и уход по router запрашивают подтверждение.
Подтверждённая отмена очищает RAM/отсекает callbacks до первого await, отправляет
cancel-registration capability, возвращает пустую Sign Up. Ошибка cancel не
воскрешает попытку и не удаляет уже verified аккаунт. Поздний register 202 после
локальной отмены best-effort отменяет только свою obsolete capability.

Background/inactive не отменяет регистрацию. Resume пересчитывает сроки без
сетевых запросов; общий expiry очищает состояние и открывает Sign Up. Cold launch
не восстанавливает pending экран; пользователь заново заполняет форму с новым key.
Force quit не требует callback: невостребованная серверная попытка ограничена TTL.
Login403 предлагает новую регистрацию; email-only resend/recovery удалён.
202 подтверждает намерение отправки, доставка не гарантируется. Ошибки английские,
серверные payload/stack traces/credentials не логируются. Existing profile/password/
logout/refresh/deletion и новая иконка остаются в сохранённом baseline.

## Проверки

Cwd /Users/verliiar/web_dict_ai. macOS, Flutter3.50.1 / Dart3.14.0, исходный SDK
и lock не обновлялись. Для sandbox использована прежняя APFS-копия SDK того же
содержимого /tmp/sobrano-flutter-sdk и XDG_CONFIG_HOME=/tmp/sobrano-flutter-config.
DASH__SUPPRESS_ANALYTICS=true, Flutter CLI с --suppress-analytics.

| Проверка | Actual | Status | Ограничение |
|---|---|---|---|
| Формат всех 13 изменённых Dart paths | 0 changes | PASS | Финальный source |
| Прямой `dart analyze lib test` | 0 errors/warnings, 46 SDK deprecation info | PASS | Не Flutter wrapper |
| `flutter analyze --no-pub` | analysis-server telemetry write denied | FAIL environment | Стандартная проверка не завершена |
| `flutter test --no-pub` | localhost bind denied, 51 files не загружаются | FAIL environment | Обычным runner тесты не выполнены |
| Host API/state/storage/session | 19/45/12/17 PASS | PASS | Реальные test files, HTTP fixtures |
| Host activation widget / login layout / router | 16/15/11 PASS | PASS | Не native keyboard/autofill |
| Все51 suites через host с isolated widget rerun | 900 PASS /1 environment FAIL | Частичный PASS | Existing actual loopback redirect socket test blocked |
| `flutter build ios --simulator --debug --no-pub` | CoreSimulator unavailable, SwiftPM/clang cache write denied | FAIL environment | Native binary не собран |
| Реальный PostgreSQL/Gateway/Gmail E2E и физический iPhone | Не запускались этим поручением | NOT RUN | Нужен контролируемый тестовый ящик и устройство |
| .32-01/.32-02 independent read-only review | ДваP2 idempotency исправлены; новых findings нет, reviewer45/45PASS | PASS | API/state scope |
| .33-01 final integration review | Новых findings нет; обаP2 закрыты, reviewer61/61PASS | PASS | Полный source/test/doc diff, внешние E2E не проверены |

Альтернативный runner компилирует каждый настоящий *_test.dart в отдельный kernel
cached frontend_server_aot, запускает свежий flutter_tester с --disable-vm-service
--non-interactive --use-test-fonts, FLUTTER_TEST=true, build/unit_test_assets.
Declarer/Suite/Invoker из существующего test_api не меняют исходные expectations.
Это не стандартный flutter test PASS. Логи текущей сессии:
/tmp/sobrano-reg-v2-all-host/{summary.log,host-results.json,compile-*.log,test-*.log}.
Стандартные логи: /tmp/sobrano-reg-v2-{flutter-analyze,flutter-test,build}.log.
Baseline и isolated diff scripts: /tmp/sobrano-registration-v2-baseline.

Первый полный проход: 884PASS/1socket environment FAIL и один test-file TIMEOUT.
Timeout был в новом test fixture system-back: ожидание handlePopRoute до ответа
на modal-dialog. Fixture исправлена (dialog обслуживается до await back), без
изменения production поведения. Свежая перекомпиляция и отдельный повтор всех16
activation widgets PASS. Итоговый агрегат900/1 для51 suites записан в
/tmp/sobrano-reg-v2-all-host/final-results.json; исходный host-results.json сохранён.
Widget rerun log: /tmp/sobrano-reg-v2-screen-delta/{summary.log,test-0.log}.
Это не заявление о полностью зелёном стандартном flutter test.

## Изменённые Dart files

- `lib/core/network/auth_interceptor.dart`
- `lib/core/router/app_router.dart`
- `lib/features/auth/data/auth_api.dart`
- `lib/features/auth/data/dto/email_activation_dto.dart`
- `lib/features/auth/presentation/auth_notifier.dart`
- `lib/features/auth/presentation/email_activation_screen.dart`
- `lib/features/auth/presentation/login_screen.dart`
- `test/features/auth/auth_api_test.dart`
- `test/features/auth/email_activation_notifier_test.dart`
- `test/features/auth/email_activation_screen_test.dart`
- `test/features/auth/ios_login_layout_test.dart`
- `test/features/auth/session_navigation_test.dart`
- `test/support/registration_fixtures.dart`

## Ручная проверка на сервере и iPhone — NOT RUN

1. Сверить deployed Gateway/Auth/Notification и migration15 с контрактом .51–.53.
   Backend source/status и слова о deploy сами по себе не доказывают frontend E2E.
2. В обычном Mac terminal повторить flutter analyze, flutter test и simulator build.
3. Sign Up на контролируемый ящик: Verify открывается автоматически, нет JWT.
   Отдельно проверить Inbox/Spam; не сохранять реальный code/password/JWT в evidence.
4. Проверить invalid_code, code_expired, paste/leading zeros и oneTimeCode autofill.
   Verify успех сразу открывает Record, без нового ввода credentials/login.
5. Resend до/после cooldown, актуальный reference, oldcode superseded. Проверить
   потерю ответа и same-reference retry без второго письма, не продлевая TTL/лимиты.
6. Cancel/back с обоими ответами диалога, cancel во время verify/JWT-write;
   networkcancel failure очищает local attempt, не удаляет verified user.
7. Переключиться в почту и вернуться: attempt сохраняется. Force quit/cold launch:
   только обычная авторизация, новая форма/newkey заменяет pending attempt.
8. Общий TTL и terminal410 очищают capability; replay_expired ведёт к Sign In.
   Lost register reply → retry samekey; промежуточный429 сохраняет key.
9. Переход на protectedroutes до verify не даёт data; обычный verified login,
   refresh/logout/password/profile/delete работают. iPhone320px/крупныйtext/keyboard.

## Приёмка

Текущие задачи review не означают accepted. Server/device проверки остаются
открытыми до фактического выполнения. Commit/push/deployment не выполнялись.


Итог независимого review .33-01: оба idempotency findings закрыты, новых actionable
findings нет. Reviewer самостоятельно повторил notifier45 и widget16 (61PASS),
проверил baseline/patch и агрегат900/1. Финальная повторная schema/fingerprint
команда reviewer оборвалась на reconnect; она не объявлена PASS. После восстановления
coordinator повторяет проверку metadata/links/baseline в финальной орг-delta.
