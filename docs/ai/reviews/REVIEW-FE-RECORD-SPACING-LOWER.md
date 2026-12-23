---
id: REVIEW-FE-RECORD-SPACING-LOWER
task_ids: []
reviewer: spacing_review (independent-subagent)
mode: read-only
status: reviewed
---

# Дополнительный сдвиг нижней группы Record

## Scope

2026-12-22. Прямое поручение: опустить целиком группу or / Upload Audio,
Speech language, Save to, не меняя её внутренние отступы.
База: рабочее состояние после предыдущей корректировки (HEAD c1ee7ff).
[Точный delta](DIFF-FE-RECORD-SPACING-LOWER.patch).

## Findings

Независимый read-only review: actionable findings нет. Сдвиг входит в
существующий _RecordReveal и компенсируется в totalExtraGap. При
viewport <= 600 * textScale на iOS дополнительный сдвиг отключён.
Остаётся ранее отмеченное ограничение нестандартных text scaler и
динамических дополнительных элементов. На физическом iPhone не проверялось.

## Verification

Cwd: /Users/Shared/sobrano/frontend, macOS, Flutter 3.50.1, Dart 3.14.0.
Стандартный flutter wrapper не может записывать SDK cache (sandbox).
Проверки через cached frontend_server_aot и flutter_tester,
анализ через прямой Dart SDK binary.

- dart format --output=none --set-exit-if-changed (два изменённых файла): PASS.
- dart analyze (оба файла): PASS, два существующих info о material.dart.
- ios_record_flow_test, record_discard_test, anonymous_flow_test: 52 PASS.
- record_screen_capture_test с Manrope, геометрией и переходами: 1 PASS.
- git diff --check (изменённые Dart-файлы): PASS.

## Result

В fixture 390×844 весь блок сдвинут ещё приблизительно на 15.5 логических px,
отступ до Tab Bar около 29 px. Верхний anchor и внутренние отступы сохранены.
Проверен новый PNG. Функциональность, стиль, backend не менялись.
Коммит не создан.
