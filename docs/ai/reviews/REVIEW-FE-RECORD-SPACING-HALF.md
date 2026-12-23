---
id: REVIEW-FE-RECORD-SPACING-HALF
task_ids: []
reviewer: spacing_review (independent-subagent)
mode: read-only
status: reviewed
---

# Сокращение расстояния Personal–Tab Bar вдвое

## Scope

2026-12-22, прямое поручение: опустить целиком нижний блок на половину
текущего зазора до Tab Bar. База: рабочее состояние после предыдущей
корректировки (HEAD c1ee7ff).
[Точный delta](DIFF-FE-RECORD-SPACING-HALF.patch).

## Findings

Независимый read-only review: открытых actionable findings нет.
Сдвиг и изменение нижнего padding синхронизированы с _RecordReveal,
верхний anchor и active endpoint сохранены. Нижний fade на Record
уменьшен с 18 до 8 px, чтобы не затемнять кнопки; высота интерполируется
с прогрессом свайпа вновь до 18 px для остальных разделов.
Это визуальное изменение, не изменение навигации и hit targets.
На нестандартных viewport, text scaler и при дополнительном контенте
действуют существующие clamp/scroll. Физический iPhone не проверялся.

## Verification

Cwd: /Users/Shared/sobrano/frontend, macOS, Flutter 3.50.1, Dart 3.14.0.
Из-за ограничения записи SDK cache использованы cached frontend_server_aot,
flutter_tester и прямой Dart SDK binary.

- dart format --output=none --set-exit-if-changed (три изменённых Dart-файла): PASS.
- dart analyze (те же файлы): PASS, три существующих info о material.dart.
- ios_record_flow_test, record_discard_test, anonymous_flow_test,
  ios_navigation_test: 72 PASS.
- record_screen_capture_test с Manrope, новой геометрией, проверкой отсутствия
  перекрытия fade и переходов: 1 PASS.
- git diff --check (изменённые Dart-файлы): PASS.

## Result

В fixture 390×844: зазор от Personal до Tab Bar сокращён с ~29 до ~14.5 px.
Нижняя группа целиком сдвинута ещё на ~14.5 px. Верхний anchor и внутренние
отступы сохранены. Новый PNG визуально проверен: контур Personal и кнопка +
не затемняются. Backend не менялся, коммит не создан.
