---
id: "REVIEW-FE-002.04-05"
task_ids: ["TASK-FE-002.04"]
reviewer: "/root/auth_connection_review"
mode: read-only
status: reviewed
---

# REVIEW-FE-002.04-05

## Scope

2026-11-28. [TASK-FE-002.04](../tasks/TASK-FE-002.04.md). Проверен новый diff
поверх ранее проверенного рабочего редизайна на базе `ac2222e`.
`auth_notifier.dart:102` и `:132` передают тип ошибок запросов входа и регистрации.
`login_screen.dart:98` выбирает английское сообщение для сетевой ошибки или
тайм-аута, `:300` использует цвет ошибки поля и форму капсулы.

## Findings

[P3] `login_screen.dart:277`. При большой надписи и малой высоте над клавиатурой
плашка без ограничения могла переполнить Column и перекрыть форму. Рекомендация
reviewer — ограничить высоту плашки и сохранить прокрутку. Исправлено.
Reviewer проверил ограничение до половины доступной высоты и отдельную
прокрутку, а также регрессию короткого окна в `ios_login_layout_test.dart:322`.
Открытых замечаний нет.

## Verification

Cwd `/Users/verliiar/web_dict_ai`, macOS, Dart 3.14.0. Reviewer самостоятельно
повторил scoped `dart format --output=none --set-exit-if-changed` на трёх
изменённых Dart-файлах и `git diff --check`. PASS. Проверил итоговый лог
координатора с 62 прошедшими тестами. Самостоятельных запусков тестов
и проверок на iPhone или VoiceOver не было.
