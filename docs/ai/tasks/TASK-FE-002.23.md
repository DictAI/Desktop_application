---
id: TASK-FE-002.23
plan: PLAN-FE-002
title: "Системные уведомления Sobrano"
status: review
owner: /root
depends_on: []
scope: ["lib/app.dart", "lib/core/shell/main_shell.dart", "lib/core/shell/system_notice.dart", "lib/features/record/presentation/record_screen.dart", "lib/features/record/presentation/upload_modal.dart", "lib/features/results/presentation/result_ready_notice.dart", "lib/features/results/presentation/results_screen.dart", "lib/features/results/presentation/result_detail_screen.dart", "lib/features/results/presentation/audio_player.dart", "lib/features/workspace/presentation/workspaces_screen.dart", "lib/features/workspace/presentation/workspace_detail_screen.dart", "test/features/results/ios_ready_notice_test.dart"]
planned_paths: ["lib/core/shell/system_notice.dart"]
---

# TASK-FE-002.23 — Системные уведомления Sobrano

## Goal

Пункт 14. Единая позиция, цвет и смена уведомлений с таймером. Сохранить действие открытия точного транскрипта и границы сессии.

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

Уведомления об отправке, готовом транскрипте и ошибках используют общую позицию. Плашки исчезают по таймеру и сменяются с плавным затуханием. Точный маршрут результата и границы сессии сохранены.

[Независимый обзор](../reviews/REVIEW-FE-002.21-01.md) выполнен для исходного scope.
Приёмка пользователем не выставлена.
