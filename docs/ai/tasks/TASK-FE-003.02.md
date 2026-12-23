---
id: TASK-FE-003.02
plan: PLAN-FE-003
title: "Визуальная система и проверка компонентов"
status: review
owner: /root
depends_on: [TASK-FE-003.01]
scope:
  - test/features/record/ios_record_flow_test.dart
  - lib/core/theme/glass_widgets.dart
  - lib/features/record/presentation/upload_modal.dart
  - lib/core/theme/sobrano.dart
  - lib/core/theme/sobrano_controls.dart
  - lib/core/theme/sobrano_graphics.dart
  - lib/features/record/presentation/speech_controls.dart
  - test/design/preview.dart
  - test/design/components_test.dart
  - ../redesign/documentation/DESIGN_SYSTEM.md
  - ../redesign/documentation/MOTION_GUIDELINES.md
  - ../redesign/documentation/TEST_REPORT.md
  - ../redesign/documentation/KNOWN_ISSUES.md
  - ../redesign/documentation/PROGRESS.md
  - ../redesign/preview/setup.png
  - ../redesign/preview/workspaces.png
  - ../redesign/preview/filters.png
  - ../redesign/preview/selection.png
  - ../redesign/preview/focus/setup.png
  - ../redesign/preview/focus/workspaces.png
  - ../redesign/preview/focus/filters.png
  - ../redesign/preview/focus/selection.png
  - ../redesign/preview/focus/microphone.gif
  - ../redesign/preview/focus/ios-setup.png
  - ../redesign/preview/focus/ios-workspaces.png
  - ../redesign/preview/focus/ios-selection.png
  - ../redesign/preview/focus/ios-active.png
  - ../redesign/preview/focus/previous.zip
planned_paths:
  - lib/core/theme/sobrano.dart
  - lib/core/theme/sobrano_controls.dart
  - lib/core/theme/sobrano_graphics.dart
  - lib/features/record/presentation/speech_controls.dart
  - test/design/preview.dart
  - test/design/components_test.dart
  - ../redesign/documentation/DESIGN_SYSTEM.md
  - ../redesign/documentation/MOTION_GUIDELINES.md
  - ../redesign/documentation/TEST_REPORT.md
  - ../redesign/documentation/KNOWN_ISSUES.md
  - ../redesign/documentation/PROGRESS.md
  - ../redesign/preview/setup.png
  - ../redesign/preview/workspaces.png
  - ../redesign/preview/filters.png
  - ../redesign/preview/selection.png
  - ../redesign/preview/focus/setup.png
  - ../redesign/preview/focus/workspaces.png
  - ../redesign/preview/focus/filters.png
  - ../redesign/preview/focus/selection.png
  - ../redesign/preview/focus/microphone.gif
  - ../redesign/preview/focus/ios-setup.png
  - ../redesign/preview/focus/ios-workspaces.png
  - ../redesign/preview/focus/ios-selection.png
  - ../redesign/preview/focus/ios-active.png
  - ../redesign/preview/focus/previous.zip
---

## Goal
Применить систему к двум компонентам по явному включению, проверить интерактивную композицию.
## Context
Этап 1 выбран пользователем. Сохраняем публичное поведение приложения без флага.
## Acceptance criteria
- [x] Единые токены, компоненты и векторный знак, состояния и Reduce Motion.
- [x] Проверены выбор языка, блокировки и выбор карточки.
- [x] Реальные рендеры и проверка в iOS Simulator.
- [x] Независимый review.
## Implementation notes
Focus, центральное окно Workspaces и анимированный микрофон только в демонстрации. Один writer. Данные примера только в test. Без изменений DTO, сервера и зависимостей.
## Verification
План из frontend — format, analyze, targeted tests, iOS Simulator, визуальный контроль.
## Result
Focus проверен на iPhone 18 Pro с iOS 27.2 в отдельной цели FocusQA. Результаты и ограничения в ../redesign/documentation/TEST_REPORT.md. Визуальная приёмка ожидается.
