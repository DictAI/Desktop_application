---
id: REVIEW-FE-002.34-01
task_ids: [TASK-FE-002.34, TASK-FE-002.35]
reviewer: /root/deletion_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.34-01

## Scope

Независимый initial review 2026-12-07; reviewer не писал проверяемые изменения
и не менял ни один файл. Отчёт сохраняет coordinator /root по сообщениям reviewer.
База — dirty snapshot `/tmp/sobrano-deletion-baseline/files`, frontend HEAD e9530d1.
Проверены APIs/wait/notifiers/interceptor/storage/router/selection/UI/tasks/plan;
регистрация/icon вне scope. Backend handlers read-only. Строки ниже относятся
к версии первого прохода до исправлений. Финальный точный diff и delta — .34-02.

## Findings

### F01 [P2] lib/features/workspace/presentation/workspace_notifier.dart:153

Impact: late Rename может разблокировать UI во время DELETE и запустить второй
параллельный run с общими timer/token fields.
Evidence reviewer: acceptWorkspace безусловно выставлял isMutating:false;
повторный delete проходил busy guard, DeletionWait не имел running guard.
Recommendation: сохранять deletion busy независимо от rename и fence активный wait;
regression acceptWorkspace во время pending → второй DELETE не отправляется.
Disposition: implementer исправил busy preservation и running guard; regression
`late rename callback cannot unlock a pending deletion`; финальный delta .34-02.

### F02 [P2] lib/features/workspace/presentation/workspace_notifier.dart:116

Impact: после ordinary 503/403/404 сохранённый deletingWorkspaceId блокировал
CRUD остальных Workspace до завершения сессии, UI Create открывал неработающую форму.
Evidence reviewer: _save блокирует target != null, все menus disabled; способа
локально закрыть неуспешную проверку не было.
Recommendation: разрешить unrelated operations либо дать явное закрытие проверки,
объяснив, что оно не отменяет серверное удаление.
Disposition: implementer добавил Close deletion check и английское пояснение;
regression ordinary503 → close check → rename другого Workspace; delta .34-02.

### F03 [P2] lib/features/auth/presentation/auth_notifier.dart:149

Impact: ошибка secure delete оставляла AuthState loading/deletingAccount, а
объявленный Retry cleanup не мог получить уже suppressed credential; новый вход
был заблокирован до отдельного выхода/перезапуска.
Evidence reviewer: finishAccountDeletion не ловил ошибку CAS delete; storage
suppresses credential до platform delete и readCredential возвращает null.
Recommendation: guarded fail-closed auth transition без удаления новой сессии,
failing-storage test с восстановлением Sign In.
Disposition: implementer добавил AppException catch с operation/deleting credential/
suppression guards, auth error и очисткой timers; regression keychain failure →
новый успешный Sign In; delta .34-02.

## Verification

Reviewer: `git diff --check` PASS. Direct Dart analyze семи изменённых non-UI
core/API/notifier файлов PASS: 0 errors/warnings, три info о скобках переданы
implementer и исправлены. Flutter CLI/network/reальные DELETE не запускались.
Первичные target2 logs содержали FAIL/TIMEOUT и не являлись финальным evidence;
это отмечено reviewer. Перепроверка фиксов и итоговых fixtures поручается delta.

## Strengths and residual risk

Дословный вывод reviewer: строгие HTTP/JSON acknowledgement, Retry-After,
ограниченное ожидание, session fencing и навигация соответствуют выбранному
контракту. Регистрация сохранена относительно исходного dirty snapshot.
Full verification/device/server E2E этот initial review не доказывает.
