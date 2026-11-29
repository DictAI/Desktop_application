---
id: TASK-FE-002.21
plan: PLAN-FE-002
title: "Элементы экрана записи"
status: review
owner: /root
depends_on: []
scope: ["lib/core/theme/glass_widgets.dart", "lib/features/auth/presentation/login_screen.dart", "lib/features/record/presentation/record_screen.dart", "lib/features/record/presentation/upload_modal.dart", "lib/core/shell/main_shell.dart", "test/features/record/ios_record_flow_test.dart", "test/features/record/record_discard_test.dart", "test/features/workspace/workspace_record_start_test.dart"]
planned_paths: ["lib/core/theme/glass_widgets.dart"]
---

# TASK-FE-002.21 — Элементы экрана записи

## Goal

Пункты 1–12 из поручения. Сохранять позицию статуса, раскрывать списки в потоке, проверять выбор по ID.

## Context

Явно выбран пользователем 2026-11-29. Изменения ограничены представлением Flutter.

## Acceptance criteria

- [x] Поведение из Goal подтверждено связанными проверками.
- [x] Независимый review или его ограничения зафиксированы.

## Implementation notes

Общие виджеты и точки доставки сообщений обслуживает /root. Контракты серверных операций сохраняются.

## Verification

| Проверка | Среда | Статус | Результат |
|---|---|---|---|
| `dart format --output=none --set-exit-if-changed`, `git diff --check` | Корень frontend, macOS | PASS | Все изменённые Dart-файлы отформатированы |
| `dart analyze` по затронутым исходникам и тестам | Корень frontend, macOS | PASS | Информационные диагностики нового SDK о `flutter/material.dart` |
| Flutter frontend server и Darwin `flutter_tester` по затронутым наборам | Корень frontend, macOS | PASS | 242 теста, включая оба ранее падавших сценария WAV |
| Ручная проверка на физическом iPhone | iPhone | NOT RUN | Устройство не использовалось |

## Result

Проверены закреплённый статус и таймер, раскрытие списка языков и сброс при смешанной речи. Крестик и отправка доступны после паузы. Варианты рабочих пространств подсвечиваются по ID.

[Независимый обзор](../reviews/REVIEW-FE-002.21-01.md) выполнен для исходного scope.
Приёмка пользователем не выставлена.

### Подсветка переключателя

Во включённом состоянии переключатель подсвечивается зелёным, галочка
удалена. `dart analyze` по двум файлам завершился без ошибок и предупреждений.
Форматирование и `git diff --check` прошли. В Flutter host runner прошли 35
тестов записи. [Независимый обзор](../reviews/REVIEW-FE-002.21-02.md)
завершён без замечаний.
