---
id: REVIEW-FE-002.30-01
task_ids: [TASK-FE-002.30]
reviewer: /root/activation_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.30-01

## Scope

2026-12-05, base e9530d1; AuthApi/DTO/AuthNotifier/AuthInterceptor/AppException и
соответствующие fixtures/tests. Reviewer не писал изменения. Backend read-only.
Ниже — дословные findings reviewer, записанные coordinator /root.

## Findings

**[P2] `lib/features/auth/presentation/auth_notifier.dart:384` — отмена во время сохранения JWT не предотвращает публикацию старого входа**

- **Impact:** пользователь переключается с выполняющегося Sign In к регистрации, но предыдущий login сохраняет токен после отмены. Новый pending-сценарий может получить доступ к основному интерфейсу через `hasValidSession()`.
- **Evidence:** `login()` проверяет `_current(operation)` перед `await _storage.saveToken(...)` на строках 179–181 и после него на строке 206. Новый `cancelActivation()` на строках 384–390 увеличивает поколение и очищает state, но не отменяет уже начавшуюся запись. `SecureStorage.saveToken()` выполняет несколько асинхронных действий без проверки поколения auth. Текущий UI вызывает `cancelActivation()` при смене вкладки. Существующий тест позднего login отменяет HTTP-ответ до записи и этот случай не покрывает.
- **Recommendation:** защитить публикацию credential от отмены во время commit либо временно запрещать отмену/смену сценария во время этой стадии. Добавить тест с блокируемым `SecretStore`, переключением сценария во время `saveToken` и проверкой отсутствия отменённого JWT.
- **Disposition:** open, передать владельцу для выбора исправления.

## Verification

Проверки reviewer: read-only diff/source review, просмотр тестов и предоставленных логов; `git diff --check` PASS. Предоставленные host suites: 52 PASS. Самостоятельно тесты не запускал; race найден анализом кода. Реальные backend/mail/device и стандартный Flutter runner не проверены. Файлы не изменял.

## Strengths and residual risk

Остальной API/state scope соответствует контракту: публичные запросы без Bearer, нет автоматического login/refresh, challenge сохраняется непрозрачно, ведущие нули сохранены, verify/resend имеют общий busy guard и отдельные deadlines, resend сохраняет verify budget, ошибки не показывают серверные payload.

## Coordinator disposition after review

2026-12-05: пользователь явно выбрал «Исправить гонку и проверить».
Исправление: SecureStorage.saveSessionIfCurrent проверяет поколение и откатывает
отменённую публикацию внутри общей очереди; более новый queued writer не удаляется.
Два targeted tests с задержанным SecretStore.write PASS (host, 16/16 suite).
Delta review: REVIEW-FE-002.30-02. Исторический finding выше не переписан.

Итог .31-01: независимый reviewer подтвердил исправление этого P2; finding закрыт
с fixture evidence, открытых замечаний по нему нет.
