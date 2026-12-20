# Временная регистрация: текущий frontend-контракт

2026-12-05, backend HEAD 8d8afd8f9ae0bc25f1db761e5b4ae2a6aa426850.
Источники read-only: docs/email-activation.md, contracts/api/openai.yml,
TASK-002.51–.53 и activation handlers/Gateway. Это заменяет .47–.49 / FE .29–.31.
Не читаются SMTP/env/keyring; backend не изменяется. Наличие локального кода
не доказывает runtime server/DB/Gmail/iPhone проверки.

| POST через Gateway | Body / header | Успех |
|---|---|---|
| /auth/register | email,password; Idempotency-Key UUID | 202 RegistrationAttempt |
| /auth/verify-email | registration_token,challenge_id,code | 200 status=verified,token,token_type=Bearer |
| /auth/resend-code | registration_token,challenge_id | 202 RegistrationAttempt |
| /auth/cancel-registration | registration_token | 200 status=cancelled |
| /auth/login | email,password | 200 token |
| /auth/refresh | {} + Bearer JWT | 200 token |

Первые пять операций публичны; capability не является JWT, не передаётся как
Authorization и не даёт доступ к данным. Public errors не запускают refresh/logout.
RegistrationAttempt: registration_id, registration_token, registration_expires_at
(UTC), registration_expires_in, challenge_id, expires_in, resend_after. Все поля
обязательны, сроки неотрицательные, zero разрешён. Строки передаются без изменений.
Код — шесть ASCII цифр, включая leading zeros. Никаких email-only resend/verify.

Новый намеренный старт — новый случайный UUID. При потере register response тот
же email/password + прежний key восстанавливает ту же попытку. Клиент хранит эти
credentials только в RAM до определённого исхода/отмены; после 202 пароль не нужен.
При изменении credentials — новый намеренный старт, не автоматический key reset.
Повторная регистрация pending email заменяет попытку/пароль, не сбрасывая квоты.
Для verified/deleting email server возвращает cover 202 без раскрытия состояния;
email_already_exists новый register не возвращает. 202 не гарантирует доставку.

Verify сохраняет JWT через существующий serialized storage guard и сразу открывает
Record без login/password. Exact capability+challenge+code retry в течение 300с
после подтверждения возвращает тот же JWT receipt; после confirmation_replay_expired
нужен Sign In. Потеря ответа не отменяет flow; UI предлагает повторить тот же код.

Resend использует capability и последний известный challenge. При потере ответа
повтор со старым reference восстанавливает current challenge без нового письма.
Успех заменяет reference/очищает code; total deadline не продлевается, verify budget
не сбрасывается. Локальные deadlines консервативны: min(absolute UTC, now+remaining,
previous deadline). Resume пересчитывает countdown/expiry, но ничего не отправляет.

Cancel: capability текущей попытки; 200 идемпотентен для отменённой попытки.
409 registration_completed не меняет verified account, stale capability 410 не
затрагивает replacement. Локальная отмена немедленно fences HTTP/JWT callbacks;
remote request best effort, ошибка не восстанавливает pending. Cold restart не
восстанавливает регистрацию. Нет гарантий cancel при kill; серверный TTL обязателен.

Ошибки: business error/code, protected 401/503 может быть пустым.
400 invalid_request/invalid_email/invalid_password/invalid_idempotency_key;
400 registration_invalid → новая форма; malformed_code/invalid_code → поправить код;
code_expired → resend. 409 idempotency_conflict → новый start; challenge_superseded
→ актуальный code/resend; challenge_conflict → новая форма; registration_completed
→ Sign In. 410 registration_expired/cancelled/superseded/inactive → очистить RAM,
Sign Up; confirmation_replay_expired → Sign In. 429 resend_cooldown/rate_limited/
attempts_exhausted → operation-specific Retry-After (safe seconds/date parser,
60с fallback). 503/network → сохранить текущую попытку и explicit retry.
Login 401 остаётся обычным отказом; 403 email_unverified предлагает продолжить
живую попытку или новую регистрацию, не email-only resend. Change email временно
недоступен как прежде; password/logout/delete/refresh сохраняются.

SHA-256 docs/email-activation.md: bf2ab55f4c741bf4c62bdbc9d4a34d5573c6eea345fb0ee14037482ffa930b4b

SHA-256 contracts/api/openai.yml: 26f2b7956766a898515a2bbc6abc06d5c9df0b55639368b42744f9c83f41ec81
