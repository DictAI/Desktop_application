---
id: REVIEW-FE-002.32-01
task_ids: [TASK-FE-002.32]
reviewer: /root/registration_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.32-01

## Scope

2026-12-05. API/state .32 против baseline current dirty tree в
/tmp/sobrano-registration-v2-baseline/files + manifest.json. Старые .28–.31,
DSStore/platform/source PNG deletion вне scope. Reviewer не писал реализацию;
findings передал coordinator /root, который сохраняет их дословно.

## Findings

**[P2] `lib/features/auth/presentation/auth_notifier.dart:280` — terminal register retry сохраняет недействительный Idempotency-Key**

- **Impact:** после потери ответа register и последующего `410 registration_expired/cancelled/superseded/inactive` пользователь не может заново зарегистрироваться с теми же credentials: следующий submit опять использует старый ключ.
- **Evidence:** `_terminalRegistrationError()` применяется только к verify/resend. В register catch код 410 получает `ApiFailureKind.invalidResponse` из общего mapper, `_uncertain()` считает его повторяемым и сохраняет `_registerRetry` на строках 280–295. Следующий вызов register выбирает прежний key на строках 243–247. Backend прямо запрещает оживление истёкшей/отменённой/заменённой попытки старым ключом.
- **Recommendation:** обработать terminal registration errors до вычисления retryable: очистить intent/key и выбрать Sign Up либо Sign In согласно коду. Добавить тест timeout → same-key register retry получает 410 → новый явный submit получает новый key.
- **Disposition:** open.

**[P2] `lib/features/auth/presentation/auth_notifier.dart:287` — rate limit сбрасывает ещё не разрешённый idempotency intent**

- **Impact:** после timeout → same-key retry → `429 rate_limited` следующее повторение с прежними credentials неожиданно начинает новую попытку. Если первоначальный register уже был обработан, новый ключ заменяет его, ротирует код и может инициировать дополнительное письмо.
- **Evidence:** 429 имеет kind `rateLimited`, не входит в `_uncertain()`/retryable server kinds; строка 287 очищает `_registerRetry`. После Retry-After register создаёт новый ключ. Backend учитывает IP quota и для network retries, поэтому 429 не доказывает отсутствие первоначально созданной попытки.
- **Recommendation:** сохранять исходный intent/key через recoverable 429/503 до определённого исхода, явного cancel или изменения credentials. Добавить timeout → 429 → retry test, проверяющий одинаковый key во всех трёх запросах.
- **Disposition:** open.

## Verification

Проверки reviewer, cwd `/Users/verliiar/web_dict_ai`:

- `git diff --check` — PASS.
- Самостоятельный повторный запуск готового compiled activation-notifier host suite — **36/36 PASS**.
- Прочитано предоставленное evidence: AuthApi19/notifier36/session17/storage12 — **84 PASS**.

## Strengths and residual risk

Остальной API/state scope соответствует контракту .51–.53: capability-only activation, verify JWT без дополнительного login, RAM-only pending, общий TTL, отдельные resend/verify ограничения, cancellation/stale-response fencing и guarded storage с сохранением suppression.

Ограничения: kernels самостоятельно не перекомпилировались; найденные register retry ветки существующими 36 тестами не покрыты. UI/task .33, окончательные организационные записи, стандартные Flutter runner/native build и реальные backend/DB/mail/device проверки не входят в этот проход. Файлы reviewer не изменял.

## Coordinator disposition

Оба замечания исправлены в выбранном scope согласно AGENTS/WORKFLOW: terminal
errors обрабатываются до retryable, intent сохраняется через 429. Добавлены
4 terminal retry tests и timeout→429→retry. Также self-check добавил cleanup
retry credentials при dispose страницы после неопределённого ответа. Targeted
notifier 42/42 PASS после исправлений. Независимое delta review — .32-02.

Итог .32-02: независимый reviewer подтвердил закрытие обоих P2, новых findings нет.
