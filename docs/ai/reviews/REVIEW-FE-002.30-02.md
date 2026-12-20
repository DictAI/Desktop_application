---
id: REVIEW-FE-002.30-02
task_ids: [TASK-FE-002.30]
reviewer: /root/activation_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.30-02

## Scope

2026-12-05, delta к .30-01: SecureStorage.saveSessionIfCurrent, login и
abandonPublicPage, blocking credential tests. Reviewer полностью read-only;
ниже дословно переданный итог, записан coordinator /root.

## Findings

Исходный P2 по отмене во время OS token write исправлен: публикация и rollback выполняются внутри общей storage-очереди. Два новых теста покрывают отмену с pending-регистрацией и сохранность следующего queued token writer. Предоставленный suite: 16 PASS.

**[P2] `lib/core/storage/secure_storage.dart:207` — rollback может восстановить локально отозванный токен**

- **Impact:** после неудачного logout сохранённый JWT намеренно скрывается через `credentialCleanupPending`. Если следующая попытка login отменяется во время записи, rollback может снова разрешить использование старого JWT.
- **Evidence:** `previousToken` читается напрямую из `_secrets` на строке 193, независимо от suppression-state. При rollback `_saveValue('jwt_token', previousToken)` на строке 207 снимает `_suppressedCredentials` через строку 158. Исходная ситуация retained JWT после failed logout уже документирована тестом `session_navigation_test.dart:289`. Новые cancellation-тесты начинают с пустого storage и её не покрывают.
- **Recommendation:** сохранять исходное состояние suppression и при rollback сохранять локальный отзыв credentials. Добавить тест failed logout → canceled login write → `getToken`/`readCredential`/HTTP остаются без доступного JWT; последующая разрешённая новая сессия сохраняется.
- **Disposition:** open.

## Verification

Проверки reviewer: read-only source/diff/test/log review, `git diff --check` PASS. Самостоятельный runtime test не выполнялся. UI/router и полный организационный diff будут проверены отдельно. Файлы не изменял.

## Strengths and residual risk

`abandonPublicPage()` синхронно инвалидирует операции и откладывает notification до microtask; в пределах этого delta дополнительных findings нет.

## Coordinator disposition after review

Это крайний случай rollback в уже выбранном пользователем исправлении .30-01.
Исправлен с сохранением исходного suppression-state внутри общей очереди.
Добавлен targeted failed logout → cancelled login → без доступного JWT → новая
разрешённая сессия. Host suite 17/17 PASS. Финальная независимая сверка — .31-01.

Итог .31-01: независимый reviewer подтвердил исправление этого P2; finding закрыт
с fixture evidence, открытых замечаний по нему нет.
