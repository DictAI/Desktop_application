---
id: REVIEW-FE-RECORD-SPACING-ANCHOR
task_ids: []
reviewer: spacing_review (independent-subagent)
mode: read-only
status: reviewed
---

# Нижняя группа: позиционирование по фактической высоте

## Scope

2026-12-22, прямое поручение: поднять нижнюю группу на половину текущего
зазора между видимым кругом микрофона и Upload Audio. Пользователь сообщил,
что прежнее адаптивное смещение не отображалось на его экране.
База: рабочее состояние после предыдущей корректировки (HEAD c1ee7ff).
[Точный delta](DIFF-FE-RECORD-SPACING-ANCHOR.patch).

## Findings

Независимый read-only review: открытых actionable findings нет.
Вместо порога высоты для смещения используется layout измеренных трёх групп.
На обычном экране зазор до Tab Bar равен 40 px; на коротких экранах
используется доступное пространство и сохраняется прокрутка. Установившийся
верхний anchor и активный центр сохранены, порядок/функция hit testing,
painting, semantics и существующие reveal-анимации не менялись.
Нижний fade возвращён к 18 px как у других разделов.
Новый целевой зазор может сместить группу вниз на более высоких экранах,
где прежняя эвристика оставляла больше пространства. Private render box
не поддерживает intrinsic/dry layout; текущий родитель его не использует.
Причина расхождения с физическим экраном не установлена: предыдущие
пороги могли отключать смещение, но проверить запущенную сборку нельзя.

## Verification

Cwd: /Users/Shared/sobrano/frontend, macOS, Flutter 3.50.1, Dart 3.14.0.
Использованы cached frontend_server_aot, flutter_tester и прямой Dart SDK
binary из-за ограничения записи SDK cache.

- dart format (три изменённых Dart-файла): PASS.
- dart analyze (те же файлы): PASS, три существующих info о material.dart.
- ios_record_flow_test, record_discard_test, anonymous_flow_test,
  ios_navigation_test: 72 PASS.
- record_screen_capture_test с Manrope, новой геометрией, проверкой
  отсутствия перекрытия fade, размерами всего shell 390x844, 375x812,
  393x852, 430x932 и переходами: 1 PASS.
- git diff --check (изменённые Dart-файлы): PASS.
- Реальный iPhone / iOS simulator: NOT RUN (CoreSimulatorService недоступен).

## Result

На референсном экране 390x844 нижняя группа поднята на ~25 px, зазор от
Personal до Tab Bar составляет ~40 px, половина прежнего зазора
микрофон–Upload Audio. Верхний anchor и внутренние отступы сохранены.
Новый PNG визуально проверен. Backend не изменялся, коммит не создан.
