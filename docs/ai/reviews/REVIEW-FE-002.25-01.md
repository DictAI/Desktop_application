---
id: REVIEW-FE-002.25-01
task_ids: [TASK-FE-002.25]
reviewer: /root/profile_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.25-01

## Scope

2026-11-30. Независимый reviewer `/root/profile_review` не писал реализацию
и не изменял source/test/docs/config. Отчёт фиксирует coordinator `/root`
по сообщениям reviewer. Проверены точные paths TASK-FE-002.25, собственные
добавления active-plan/PLAN-FE-002 и новые task/source/test файлы.

База: исходный dirty snapshot `/tmp/sobrano-profile-baseline`, HEAD ac2222e.
Посторонний пользовательский diff не включён в оценку. Исторический локальный source/test delta `DIFF-FE-002.25.patch` (untracked, сохранён без изменений)
отделён от pre-existing edits. Backend `/Users/verliiar/sobrano_back` HEAD377ed6b
читался без изменений: принятые .45/.46, OpenAPI и реальные handlers/services.
Исходная удалённая frontend карточка недоступна, локальная карточка явно фиксирует
восстановленный из прямого поручения пользователя scope, а не выдаёт неизвестные
критерии за прочитанные.

## Findings

Ниже findings reviewer переданы coordinator и исправлены implementer.
Финальный независимый rerun завершён; первоначальные номера строк относятся
к проверенному на первом проходе состоянию.

### F01 [P2] Refresh CAS racing account deletion snapshot

- File: `lib/features/auth/presentation/profile_notifier.dart:91–110` исходного diff.
- Impact: JWT менялся после snapshot удаления; даже подтверждённый DELETE
  оставлял экран busy и credential сохранённым.
- Evidence reviewer: `/tmp/sobrano-review-race.dart`: SAVED_REPLACEMENT true,
  PENDING/BUSY true, AUTH loading/deleting, DELETE с новым JWT.
- Recommendation: fence renewal до чтения credential, дождаться queued CAS,
  привязать expiry к итоговому snapshot; проверить оба interleavings.
- Implementer fix: async beginAccountDeletion fence-before-read; tests queued
  CAS=false/true в profile_test; 101-test final host PASS.
- Disposition: fixed with evidence; independent rerun PASS.

### F02 [P2] Expected batch shutdown shown as expired login

- File: `lib/core/shell/main_shell.dart:134` исходного diff.
- Impact: при DELETE503 показывалось ложное указание войти заново при живом
  retry JWT, хотя Profile просит продолжить удаление.
- Evidence reviewer: actual-App `/tmp/sobrano-review-banner-test.dart`,
  FALSE_EXPIRY_NOTICE 1; expect findsNothing FAIL.
- Recommendation: не отображать ожидаемую batch ошибку в deleting-режиме;
  оставить реальные expiry/DELETE401 в штатном auth flow.
- Implementer fix: clear/suppress expected shell notice; actual-App503→retry200
  regression проверяет отсутствие ложного notice и redirect на Profile.
- Disposition: fixed with evidence; independent rerun PASS.

### F03 [P2] Caller disposed during keychain preparation

- Files: `auth_notifier.dart:beginAccountDeletion`, `profile_notifier.dart` lease.
- Impact: уход со страницы во время чтения keychain создавал глобальный
  deleting-режим без единого DELETE и активного owner controller.
- Evidence reviewer: `/tmp/sobrano-review-dispose.dart`, DELETING true,
  DELETE_COUNT 0 после завершения заблокированного чтения.
- Recommendation: retain provider до первого await или отменять подготовку
  при dispose с восстановлением renewal.
- Implementer fix: early busy/pending activity keepAlive и isCurrent guard;
  production ProviderContainer unsubscribe/pump и direct dispose regressions.
- Disposition: fixed with evidence; independent rerun PASS.

### F04 [P2] Renewal lost after failed preparation read

- File: `lib/features/auth/presentation/auth_notifier.dart:54–58` delta diff.
- Impact: после временной ошибки keychain старый scheduledRevision мешал
  hasValidSession перевзвести уже отменённый renewal timer.
- Evidence reviewer: `/tmp/sobrano-review-renewal-failure.dart`,
  REFRESH_AFTER_RECOVERY 0, expected1 при fake-clock advance6min.
- Recommendation: сбросить scheduling revision и восстановить scheduling
  после возобновления доступа к credential.
- Implementer fix: revision сбрасывается до await; testWidgets recovery/renewal
  regression проходит в итоговом host прогоне.
- Disposition: fixed with evidence; independent rerun PASS.

## Verification

Coordinator evidence: 101 host tests PASS + отдельно5 native channel tests PASS;
format14 PASS, dart analyze lib test — no errors/warnings, 44 SDK Material infos.
Стандартный flutter test заблокирован localhost socket policy; compile+Darwin
host runner использует существующий SDK и fakes, без изменений dependencies.
Первоначальные FAIL и точные команды/ограничения перечислены в task Verification.

Reviewer самостоятельно воспроизвёл F01–F04 в scratch и изучил API, DTO,
owner/symlink cleanup, навигацию, формы и организационные документы. Source/test
не исправлял. Независимый финальный rerun завершён:

| Check | Independent actual |
|---|---|
| Свежая frontend-server compilation + host runner | 101 PASS, 0 FAIL, `/tmp/sobrano-review-final-test.log` |
| Отдельный native channel runner | 5 PASS, 0 FAIL, `/tmp/sobrano-review-native-test.log` |
| Scoped format | 14 files, 0 changed, exit0 |
| `dart analyze lib test` | No errors/warnings; 44 SDK Material infos; exit0 |
| `git diff --check` | PASS |
| Patch baseline reconstruction | Применён в отдельной scratch-копии; все14 source/test файлов побайтово совпали с current |
| Scope paths/local links/contracts | PASS, backend377ed6b |

Финальное заключение reviewer: «review завершён, открытых actionable findings
нет. F01–F04 исправлены и подтверждены независимым повторным запуском».

## Strengths and residual risk

Пароли не обрезаются и не сохраняются; wire соответствует текущему backend;
ошибки не показывают raw backend body. Удаление требует подтверждения и
принимает только 200/status=deleted за успех. Локальная очистка ограничена owner
journal под lock; polling/record/cache закрываются штатной session isolation.

Reviewer визуально просмотрел scratch `/tmp/sobrano-profile.png`: palette/glass
компоненты сохранены. Это standalone harness, не production screenshot/MainShell.
Live backend, deployment/migrations и физический iPhone не проверены.
Pending deletion state хранится только в памяти: перезапуск приложения/истечение
JWT не гарантирует клиентское продолжение UI flow, backend cleanup durable.
Report не устанавливает accepted и не разрешает публикацию.
