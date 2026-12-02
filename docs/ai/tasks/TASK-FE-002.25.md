---
id: TASK-FE-002.25
plan: PLAN-FE-002
title: "Profile: смена пароля и удаление аккаунта"
status: review
owner: /root
depends_on: []
backend_tasks: [TASK-002.45, TASK-002.46]
scope:
  - "lib/features/auth/data/auth_api.dart"
  - "lib/features/auth/data/dto/account_profile.dart"
  - "lib/features/auth/presentation/auth_notifier.dart"
  - "lib/features/auth/presentation/profile_notifier.dart"
  - "lib/features/auth/presentation/profile_screen.dart"
  - "lib/core/router/app_router.dart"
  - "lib/core/shell/main_shell.dart"
  - "lib/core/network/api_client.dart"
  - "lib/core/network/auth_interceptor.dart"
  - "lib/shared/providers/providers.dart"
  - "lib/features/record/data/pending_upload_store.dart"
  - "test/features/auth/auth_api_test.dart"
  - "test/features/auth/profile_test.dart"
  - "test/core/router/ios_navigation_test.dart"
  - "docs/ai/tasks/TASK-FE-002.25.md"
  - "docs/ai/reviews/DIFF-FE-002.25.patch"
planned_paths:
  - "docs/ai/reviews/DIFF-FE-002.25.patch"
  - "lib/features/auth/data/dto/account_profile.dart"
  - "lib/features/auth/presentation/profile_notifier.dart"
  - "lib/features/auth/presentation/profile_screen.dart"
  - "test/features/auth/profile_test.dart"
  - "docs/ai/tasks/TASK-FE-002.25.md"
---

# TASK-FE-002.25: Profile

## Goal

Страница текущего пользователя в стилистике Sobrano, смена пароля и полное
удаление аккаунта с подтверждением и локальной очисткой.

## Context

Явное поручение пользователя 2026-11-30: реализовать TASK-FE-002.25.
В исходном checkout и cached origin/main карточки нет; remote fetch недоступен
(DNS github.com). Эта запись фиксирует выбранный пользователем scope из текущего
поручения; исходные недоступные критерии не выдаются за прочитанные.
Backend `/Users/verliiar/sobrano_back`, HEAD `377ed6b`, уже содержит принятые
TASK-002.45/.46. Сверены contracts/api/openai.yml и HTTP handlers/service.
GET /auth/me: user_id,email. POST /auth/change-password: current_password,
new_password, 201, существующие сессии остаются действительными; 8–72 UTF-8 bytes.
DELETE /auth/me: без body; только 200 {status: deleted} подтверждает очистку;
503 допускает повтор прежним JWT. .46 сохраняет маршрут Workspace DELETE;
переработка Workspace UI не входит в .25. Backend не изменяется.

## Acceptance criteria

- [x] Profile доступен из оболочки и защищён текущим auth redirect; email из GET /auth/me.
- [x] Current/New/Confirm password: обязательность, совпадение и 8–72 UTF-8 bytes; скрытие/показ, busy guard, безопасные ошибки, успех без logout.
- [x] DELETE только после явного подтверждения; Cancel не отправляет запрос. 503/timeout не объявляет успех, допускает повтор без повторного upload.
- [x] После подтверждённого удаления очищены credential/email/key, owner journal/drafts; закрыты session caches/polling и показан login. Чужие локальные данные сохраняются.
- [x] Английские строки, общие glass-компоненты и адаптивная прокрутка при клавиатуре/крупном тексте.
- [x] Релевантные формат/анализ/тесты с evidence, независимый read-only review без открытых findings выбранного scope.

## Implementation notes

Coordinator /root — единственный writer scope и общих учётных файлов.
Baseline текущего пользовательского diff: `/tmp/sobrano-profile-baseline`.
API использует общий Dio/AuthInterceptor. Во время удаления прекращается обычная
session-работа/renewal; прежний JWT сохраняется только для DELETE retry до expiry.
Локальные файлы очищаются только после подтверждённого 200 с owner-lock.
Новых dependencies, permissions, platform config, backend mutations нет.

## Verification

2026-11-30, cwd `/Users/verliiar/web_dict_ai`, macOS arm64,
Flutter SDK существующего checkout / Dart 3.14.0. Зависимости/SDK не обновлялись.

| Command / scenario | Actual | Status / limitation |
|---|---|---|
| `dart analyze lib test` через cached dart-sdk binary | Нет errors/warnings; 44 информационных SDK deprecation diagnostics Material | PASS; стандартный flutter wrapper не может писать SDK cache |
| Flutter frontend server + Darwin `flutter_tester` через `/tmp/sobrano-profile-runner.dart` | 101 PASS, 0 FAIL: Profile/API/auth/session/navigation/interceptor/journal/account-cleanup, в том числе подтверждённый DELETE через настоящий router, owner drafts cleanup и возврат на login, оба refresh/CAS interleavings и уход/dispose во время keychain read | PASS host, не device/live server |
| Отдельный native channel host runner `/tmp/sobrano-ios-session-runner.dart` | 5 PASS, 0 FAIL: migration/read/write/delete failures, logout/401 | PASS host; suites изолированы от FlutterSecureStorage.setMockInitialValues |
| Расширение общего host harness | 96 PASS/5 FAIL при смешивании native channel suite и ранее подменённого mock platform singleton; отдельно native suite 5/5 PASS | FAIL harness isolation → исправлено разделением запусков, product tests не менялись |
| Screenshot scratch capture | PNG просмотрен: Profile использует общие glass и palette; scratch harness после capture завис и остановлен, не учитывается как PASS suite | Manual visual only; standalone AppBar отличается от MainShell |
| Начальный Profile host прогон | 13 PASS, 1 FAIL: async fixture проверял отправку раньше auth interceptor; ожидание адаптера исправлено | FAIL → исправлено, итог PASS выше |
| `flutter test --no-pub …` | Сначала SDK lockfile/tool_state permissions; запуск cached tools со scratch XDG config дошёл до запрета localhost server socket | FAIL environment, тесты этим runner не выполнялись; заменён host runner |
| `git diff --check` | Whitespace ошибок нет | PASS |
| Scoped `dart format --output=none --set-exit-if-changed` | 14 files, 0 changed, exit0; reviewer повторил независимо | PASS |
| Независимый read-only delta review | Свежая компиляция: 101/101 + отдельно native5/5; analyze no errors/warnings; patch применён к baseline и все14 файлов побайтово совпали | PASS; F01–F04 подтверждены исправленными, открытых findings нет |
| Live backend/device smoke, platform build | Не запускались: общий Dart scope, серверные credentials и подготовленный device не предоставлены; реальные destructive операции не выполнялись | NOT RUN |

Точные host команды (scratch harness импортирует перечисленные настоящие tests):

```sh
/Users/verliiar/flutter/bin/cache/dart-sdk/bin/dartaotruntime /Users/verliiar/flutter/bin/cache/artifacts/engine/darwin-x64/frontend_server_aot.dart.snapshot --sdk-root /Users/verliiar/flutter/bin/cache/artifacts/engine/common/flutter_patched_sdk/ --target=flutter --packages=.dart_tool/package_config.json --output-dill=/tmp/sobrano-profile-runner-final.dill /tmp/sobrano-profile-runner.dart
FLUTTER_TEST=true /Users/verliiar/flutter/bin/cache/artifacts/engine/darwin-x64/flutter_tester --disable-vm-service --non-interactive --use-test-fonts --flutter-assets-dir=build/unit_test_assets /tmp/sobrano-profile-runner-final.dill
```

Отдельный native runner компилируется тем же способом из
`/tmp/sobrano-ios-session-runner.dart`. Reviewer независимо создал
`/tmp/sobrano-review-final.dill` и `/tmp/sobrano-review-native.dill`;
итоги `/tmp/sobrano-review-final-test.log` и `/tmp/sobrano-review-native-test.log`.

## Result

Добавлены AccountProfile DTO, ProfileNotifier и ProfileScreen; обновлены AuthApi,
router, shell, providers, auth/interceptor, owner journal cleanup и тесты scope.
Email читается с сервера. Смена пароля отправляет оба поля и не завершает сессию.
Удаление требует подтверждения, умеет явно повторять неизвестный/pending исход,
не принимает 202/неверный JSON за deleted. При подтверждённом 200 owner drafts/
receipts удаляются под journal lock, затем штатный logout удаляет JWT/email/key
и приводит к login. Закрытие batch session останавливает polling, запись,
preview/share caches существующим механизмом account isolation.

При pending deletion обычная работа и renewal приостановлены, поздний ordinary
401 того же JWT не уничтожает DELETE retry identity; DELETE401 и expiry
сохраняют штатное завершение сессии. Нет автоматических destructive retries.
Pending deletion сейчас сохраняется в памяти: экран просит оставаться открытым
до подтверждения. Перезапуск/истечение JWT не гарантирует клиентское продолжение
этого UI flow; backend выполняет durable cleanup независимо. Физический iPhone
и развёрнутый backend не проверены. Workspace UI вне .25 не менялся.

Независимый read-only reviewer `/root/profile_review` нашёл четыре P2:
F01 queued refresh CAS racing deletion snapshot; F02 ложный batch session-expired
notice во время ожидаемого shutdown; F03 dispose caller во время keychain read;
F04 renewal не перевзводился после неуспешной подготовки. Implementer исправил
все четыре и добавил regressions. Финальный host прогон 101/101 PASS + 5/5
channel PASS. Независимый delta rerun завершён: 101/101 + 5/5 PASS; F01–F04
подтверждены исправленными, открытых findings нет. [Отчёт](../reviews/REVIEW-FE-002.25-01.md). Accepted не ставится.
Исторический локальный source/test diff `../reviews/DIFF-FE-002.25.patch` (untracked) построен относительно
исходного пользовательского snapshot, а не относительно Git HEAD.
Статус accepted не выставляется. Commit/push не выполнялись.

## Согласование с опубликованной карточкой при rebase — 2026-12-02

Исходная draft-карточка из origin/main сохранена ниже как история требований.
Её blocker удаления относился к backend 92ad6e4; реализация сверена с более
новым 377ed6b (см. Context). Актуальный статус review, owner /root.
Форма дополнена current password по контракту; экран показывает серверный email.
Требования навигации, защиты записи, Cancel, адаптивности и сохранения данных
при ошибке сохраняются; при pending deletion обычная работа приостановлена
для безопасного повтора DELETE. Проверка на физическом iPhone остаётся NOT RUN.

### Историческая draft-карточка origin/main

```markdown
---
id: "TASK-FE-002.25"
plan: "PLAN-FE-002"
title: "Добавить страницу профиля Sobrano"
status: "draft"
owner: "unassigned"
depends_on: []
scope:
  - "lib/core/router/app_router.dart"
  - "lib/core/shell/main_shell.dart"
  - "lib/features/auth/data/auth_api.dart"
  - "lib/features/auth/presentation/auth_notifier.dart"
  - "lib/features/auth/presentation/profile_screen.dart"
  - "test/core/router/ios_navigation_test.dart"
  - "test/features/auth/profile_screen_test.dart"
planned_paths:
  - "lib/features/auth/presentation/profile_screen.dart"
  - "test/features/auth/profile_screen_test.dart"
---

# TASK-FE-002.25 — Страница профиля Sobrano

## Goal

Добавить раздел Profile с иконкой пользователя в нижней навигации. Сделать простой экран в стиле Sobrano, с email текущего пользователя и кнопками **Change password** и **Delete account**.

## Context

Раздел доступен после входа. Оформление соответствует существующим экранам и использует Manrope, тёмный фон, матовое стекло навигации и стеклянные кнопки. Подписи, подтверждения и сообщения об ошибках на английском.

В проверенной копии backend (`92ad6e4`) доступен защищённый `POST /auth/change-password`. Маршрут полного удаления аккаунта в Gateway и Auth Service отсутствует. Для подключения Delete account требуется согласованный backend-контракт, включая момент подтверждения удаления и судьбу связанных данных. Это внешняя зависимость для завершения задачи.

## Acceptance criteria

- [ ] В нижней панели после Results есть иконка профиля. При открытии Profile подсветка и индикатор работают так же, как у остальных вкладок. Экран доступен только авторизованному пользователю.
- [ ] Экран показывает email текущей сессии. На ширине 320 px с увеличенным шрифтом и открытой клавиатурой поля и действия остаются доступны.
- [ ] Change password открывает форму нового пароля и подтверждения. Проверяются совпадение полей и требования подтверждённого backend-контракта. После отправки интерфейс показывает успех или понятную ошибку и обрабатывает сессию согласно контракту.
- [ ] Delete account визуально выделено как необратимое действие. Диалог объясняет последствия и предлагает Cancel и Delete account. Cancel закрывает диалог. Подтверждение запускает серверное удаление; повторное нажатие во время запроса недоступно.
- [ ] После подтверждённого сервером удаления приложение очищает сессию и принадлежащие аккаунту локальные данные и возвращает пользователя на Sign In. При ошибке показывается сообщение, доступ к профилю сохраняется.

## Implementation notes

Переиспользовать нижнюю навигацию, стеклянные поля, диалог и системные уведомления. При переходе в Profile сохранять действующую защиту активной записи. Запросы выполнять через общий авторизованный клиент. Перед подключением удаления сверить фактический контракт; очистка локальной сессии выполняется после подтверждения результата от сервера.

## Verification

| Сценарий | Ожидаемый результат | Статус |
|---|---|---|
| Widget-тесты навигации и экрана Profile | Вкладка, охрана маршрута, узкий экран и крупный текст | NOT RUN |
| Тесты формы и смены пароля | Валидация, успех, ошибка и обработка сессии | NOT RUN |
| Тесты Delete account | Отмена, один запрос при подтверждении, ошибка и очистка после успеха | NOT RUN |
| Проверка на iPhone | Экран, клавиатура и навигация | NOT RUN |

## Result

Карточка подготовлена. Реализация и назначение исполнителя ожидают отдельного выбора.
```

## Verification / Result разрешения rebase — 2026-12-02

Scope текущего поручения: согласование 8201bb1 с origin/main b19d2f9.
Конфликты кода разобраны по hunks: shell/auth/nav включают Profile и deletion
guards; result_detail_screen/transcript_view и их тесты сохраняют независимую
прокрутку и объединение соседних реплик из origin/main. Общий дизайн, запись,
логотип iOS и задачи .26–.31 сохранены. Draft .25 сохранён выше как история;
актуальный статус review, приёмка не назначена.

[Текущий source/test/platform diff](../reviews/DIFF-REBASE-8201bb1.patch)
построен относительно b19d2f9. Исторический локальный patch .25 не изменён
и не добавляется в публикацию. Проверки текущего объединения и независимый
review: [REVIEW-FE-002.25-02](../reviews/REVIEW-FE-002.25-02.md).
Git index не может быть обновлён из среды агента: `.git/index.lock` — Operation
not permitted. Поэтому rebase/push пока не завершены; текстовые конфликты
разрешены в worktree, но Git сохраняет unmerged index до `git add` пользователем.
Autostash ac38c25 (.DS_Store) остаётся в rebase metadata, посторонние данные
не удалялись. Полная проверка физического iPhone/live backend NOT RUN.
