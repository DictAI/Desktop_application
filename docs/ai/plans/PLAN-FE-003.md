---
id: PLAN-FE-003
title: "Sobrano · аудит и визуальная концепция"
status: review
owner: /root
---

## Goal
Выбранные этапы 0–1 MASTER_BRIEF. Проверяемый визуальный язык на существующих компонентах.
Остальные экраны, релиз и любые изменения backend исключены.

## Current state
Flutter 3.50.1, Riverpod, GoRouter, Dio. Общая тема Manrope и Glass.
Полный аудит находится в соседнем каталоге redesign/documentation, вне Git frontend.

## Task graph
Аудит и review .01 предшествуют реализации .02.

## Tasks
| ID | Title | Status | Dependencies | Owner | Write scope |
|---|---|---|---|---|---|
| TASK-FE-003.01 | Аудит | review | — | /root | Пять документов из .01 |
| TASK-FE-003.02 | Компоненты | review | TASK-FE-003.01 | /root | Dart, QA, пять документов из .02 |

## Verification strategy
Сверка путей и контрактов, независимый review. Для Dart проверка формата, анализ,
widget tests, рендеры и попытка запуска iOS Simulator. Отдельно фиксируем недоступные проверки.

## Risks and decisions
Контакты не доказывают членство. Демо-данные допустимы только в тестовой композиции.
Пилот по явному флагу, без изменения общей темы, навигации и поведения по умолчанию.

## Completion
До подтверждения концепции реализацию дальше не переносим. Приёмка и публикация не заявлены.
