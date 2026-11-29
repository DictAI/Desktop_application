---
id: TASK-FE-002.22
plan: PLAN-FE-002
title: "Окна и заголовки Sobrano"
status: review
owner: /root
depends_on: []
scope: ["lib/features/record/presentation/discard_recording_dialog.dart", "lib/features/record/presentation/upload_modal.dart", "lib/features/workspace/presentation/workspaces_screen.dart", "lib/features/results/presentation/results_screen.dart", "lib/core/theme/glass_widgets.dart", "test/features/workspace/workspace_crud_widget_test.dart", "test/features/workspace/ios_workspace_test.dart", "lib/features/results/presentation/result_detail_screen.dart", "lib/features/results/presentation/audio_player.dart", "lib/features/results/presentation/transcript_view.dart", "test/features/results/ios_results_library_test.dart", "test/features/results/ios_result_detail_test.dart", "lib/core/shell/main_shell.dart", "test/core/router/ios_navigation_test.dart"]
planned_paths: []
---

# TASK-FE-002.22 — Окна и заголовки Sobrano

## Goal

Пункты 13, 15, 16. Общая поверхность окон и поле названия как при входе. Заголовки списков совпадают по размеру и положению.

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

Все три окна используют общие стеклянную поверхность, стиль заголовка и действия. Поле названия использует компонент входа. Заголовки Results и Workspaces используют одни отступы и размер.

[Независимый обзор](../reviews/REVIEW-FE-002.21-01.md) выполнен для исходного scope.
Приёмка пользователем не выставлена.

### Карточки Workspaces

Название находится рядом с папкой. Троеточие и меню используют общую
стеклянную поверхность. Проверены 320 px при масштабе текста 2 и закрытие
по Escape. Форматирование и `git diff --check` прошли. `dart analyze`
по двум файлам без ошибок и предупреждений. Flutter host runner: 52 теста
прошли. Замечания [независимого обзора](../reviews/REVIEW-FE-002.22-01.md)
исправлены. Физический iPhone не проверялся.

### Размер и положение троеточия

Стеклянная часть уменьшена до 32 × 32, область нажатия составляет
не менее 48 × 48. Кнопка центрирована по вертикали карточки.
Размер, центрирование и открытие меню проверены в узком списке и широкой
сетке. Flutter host runner: 53 теста прошли.
[Независимый обзор](../reviews/REVIEW-FE-002.22-02.md) завершён.

### Results

Пользователь выбрал дизайн действий и карточек по образцу Workspaces,
обновление открытого результата и стеклянное выделение периода.
Карточку и меню переиспользуем в двух списках. Сохраняем календарный и ручной
ввод дат и ленивый список транскрипта. Проверяем Results и Workspaces,
календарь с границами диапазона, переход к записи и экран результата.

Дополнение пользователя — матовая стеклянная нижняя навигация поверх общего
фона. Сохраняем прежние размеры панели, зоны нажатия и безопасные отступы.

Карточки и меню используют общие компоненты. В календаре полупрозрачный
фиолетовый диапазон и градиентные границы. Экран результата обновлён,
транскрипт сохраняет ленивую разметку. Нижняя панель использует ограниченное
по форме размытие и полупрозрачный градиент.

Проверки: форматирование, `git diff --check`, анализ без ошибок и
предупреждений. Darwin Flutter host runner: 43 Results и transcript,
54 навигации и записи, 53 Workspaces. Всего 150 прошедших тестов.
Замечания [независимого обзора](../reviews/REVIEW-FE-002.22-03.md) исправлены.
