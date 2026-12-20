# Account / Workspace cleanup — 2026-12-07

Scope: TASK-FE-002.34/.35. Frontend HEAD e9530d1 + исходный dirty snapshot
`/tmp/sobrano-deletion-baseline/files`; diff строится от этого snapshot, не от HEAD.
Регистрация/email activation/icon и все посторонние изменения сохранены.
Backend `/Users/verliiar/sobrano_backend`, HEAD 8d8afd8: только read-only сверка.

## Контракт и сценарий

| Операция | Только ожидаемое pending | Только подтверждение | Fallback Retry-After |
|---|---|---|---|
| DELETE /auth/me | 503, code=account_deletion_pending | 200, status=deleted | 1s |
| DELETE /workspaces/{workspace_id} | 503, error=workspace_cleanup_pending | 200, message=workspace deleted successfully | 5s |

Источники: backend `contracts/api/openai.yml` (/auth/me, /workspaces/{workspace_id}),
`services/auth-service/internal/presentation/handlers/account_handler.go`,
`services/workspace-service/internal/presentation/handlers/delete_workspace_handler.go`
и `error_handling.go`. OpenAPI описывает общие 503; точные marker и fallback
подтверждены HTTP handlers. Новых endpoints, DTO wire fields и статусов нет.

После одного подтверждения UI показывает **Deleting…**. Последовательные повторы
того же DELETE учитывают серверный Retry-After (seconds/HTTP-date), безопасный
fallback и минимум 1s против busy loop. Автоматическое окно **2 минуты**, включая
сетевое ожидание; deadline и wall-clock повторно проверяются после resume.
Большой Retry-After сохраняется между ручными окнами. Нет запросов из build.
Обычные 503, потеря ответа/соединения, 401/404 и неверные 2xx не означают успеха.
Обычная ошибка останавливает автоповторы: пользователь может **Check deletion again**.
После дедлайна предлагается такая же ручная проверка без нового подтверждения.
Закрытие проверки Workspace локально освобождает остальные действия; подпись
явно говорит, что серверное удаление не отменено. Запросить повторное удаление
позже можно обычным действием Delete.

Аккаунт сохраняет существующий deletion mode и credential для DELETE после отзыва
обычного доступа. Только подтверждённый ответ запускает owner-local cleanup,
credential CAS и переход в Sign In. Ошибка Keychain закрывает доступ локально с
безопасным сообщением, позволяя новый Sign In; новая сессия не удаляется старым CAS.
Workspace удаляется только из локального списка своего ID; запись сбрасывает выбор,
сохраняя активную операцию, details закрываются router signal; уже существующая
Results library обновляется через её provider. Остальные Workspace не очищаются.

## Verification

Cwd `/Users/verliiar/web_dict_ai`. Flutter 3.50.1 / Dart 3.14.0, macOS.
Используется подготовленная копия того же SDK `/tmp/sobrano-flutter-sdk`;
SDK/dependencies/lock/platform config не обновлялись. Часы управляемые,
HTTP fixtures не отправляют запросы в сеть и не удаляют реальные данные.

| Проверка | Статус | Evidence / ограничение |
|---|---|---|
| Targeted fixtures | PASS | final-target: 6 affected suites, 93 PASS / 0 FAIL; core 7, auth deletion 16, activation screen 16, workspace deletion 26, session navigation 17, iOS navigation 11 |
| Full host suite + affected reruns | PASS | 54 suites: итог 950 PASS / 0 FAIL. Initial full: 941/8; после fixes affected reruns заменяют устаревшие failures |
| `dart analyze lib test` | PASS | 0 errors/warnings; 48 SDK Material deprecation info |
| `flutter --suppress-analytics analyze --no-pub` | FAIL | Автоматическая проверка безопасности отклонила обращение Flutter tool к cloud metadata endpoint; повторный обход не выполнялся |
| `flutter test` CLI | NOT RUN | Flutter CLI оставлен заблокированным; безопасный локальный host runner выполняет те же test declarations без Flutter CLI/network |
| `dart format --output=none --set-exit-if-changed <19 changed Dart paths>` / `git diff --check` | PASS | 19 files, 0 changed; whitespace clean. Исходные unrelated форматные отличия сохранены |
| Device/server E2E | NOT RUN | Не предоставлены disposable account/workspaces. Реальные данные не удалялись |
| Native build | NOT RUN | Нет platform changes; host fixtures не доказывают запуск на iPhone |

Локальный host runner компилирует каждый настоящий *_test.dart frontend_server
и выполняет flutter_tester с test_api Declarer/Suite/Invoker и FLUTTER_TEST=true.
Это не стандартный flutter test CLI; test expectations не подменяются. Никакой
реальной почты, 60s ожидания или сетевого удаления в fixtures нет.

## Изменённые файлы

- API и общий wait: auth_api.dart, workspace_api.dart, core/network/deletion_wait.dart.
- Session fencing: auth_interceptor.dart, secure_storage.dart (revision probe),
  auth_notifier.dart (только новый deletion completion CAS).
- State/UI: profile_notifier.dart, profile_screen.dart, workspace_notifier.dart,
  workspaces_screen.dart, record_notifier.dart (только workspaceDeleted),
  app_router.dart и auth_listenable.dart (только закрытие удалённых details).
- Tests: новые core/network/deletion_wait_test.dart, auth/deletion_pending_test.dart,
  workspace/deletion_pending_test.dart, support/deletion_fixtures.dart;
  существующие profile_test.dart, workspace_crud_widget_test.dart обновлены под UI.
- Учёт: active-plan, PLAN-FE-002, задачи .34/.35, этот документ, isolated diff/review.

## Независимое review

Reviewer `/root/deletion_review`, полностью read-only, не писал реализацию.
F01: late rename разблокировал pending delete — исправлено сохранением busy и
running guard. F02: ошибка DELETE блокировала остальные Workspace — добавлено
явное локальное закрытие проверки. F03: ошибка secure delete оставляла auth
loading — добавлен guarded fail-closed переход и проверка нового входа.
F04 delta: закрытие/повторное открытие того же target теряло длинный Retry-After —
исправлено RAM-only map проверок по ID/сессии. Новый regression PASS (26 workspace tests).
Все четыре исправления независимо подтверждены reviewer; финальный report .34-02 завершён.
Accepted не выставлен.

Full host также обнаружил lifecycle-регрессию нового навигационного сигнала: ref.watch
auth пересоздавал StateProvider с лишним teardown timer. Исправлено стабильным
provider + ref.listen с очисткой только непустого значения. 16 activation screen
и 28 navigation tests повторно PASS без изменений регистрации.

## Осталось для реального подключения

API остаётся на существующем Gateway/API_BASE_URL. Изменений backend/server config
не требуется по сверенным handlers. Нужен ручной smoke на disposable данных:
pending → confirmed для обоих DELETE, возврат из background, отсутствие удалённого
Workspace/выбора/details и вход после удаления аккаунта. Отдельно выполнить
стандартные flutter analyze/test в окружении без блокировки Flutter CLI.
