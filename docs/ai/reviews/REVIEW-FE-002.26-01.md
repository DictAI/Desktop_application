---
id: REVIEW-FE-002.26-01
task_ids: [TASK-FE-002.26]
reviewer: /root/result_scroll_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.26-01

## Scope

2026-12-01, независимый reviewer /root/result_scroll_review. База c65973b,
исходный status чистый по evidence координатора. Проверен tracked diff:
lib/features/results/presentation/result_detail_screen.dart,
test/features/results/ios_result_detail_test.dart,
docs/ai/plans/PLAN-FE-002.md, docs/ai/active-plan.md;
новая docs/ai/tasks/TASK-FE-002.26.md прочитана полностью.
Reviewer пишет только этот отчёт. API, auth, платформенные исходники вне scope.

## Findings

### F01 [P2] test/features/results/ios_result_detail_test.dart:813

Impact: Новый gesture test падал до проверки независимости прокрутки.
Evidence: Первый /tmp/sobrano-scroll-host.log: drag Summary использовал точку
(128.1, 783.6) вне root 320×568; summary.pixels остался 0.
Recommendation: После ensureVisible дождаться layout перед вычислением drag point.
Disposition: fixed with evidence. Implementer добавил pumpAndSettle после обоих
ensureVisible; повторный host log содержит PASS нового теста.

### F02 [P2] lib/features/results/presentation/result_detail_screen.dart:217

Второе место: строка 243, Scrollbar транскрипта.
Impact: Перетаскивание видимой полосы прокрутки не связано с внутренней
областью; на iOS CupertinoScrollbar может бросить assertion/null controller,
либо использовать внешний PrimaryScrollController вместо нужной области.
Evidence: Оба Scrollbar без controller, child имеет primary:false. В текущем
Flutter RawScrollbarState._effectiveScrollController использует только явно
переданный controller или PrimaryScrollController.maybeOf(context).
Внешний primary ScrollView скрывает его через PrimaryScrollController.none.
handleThumbPressStart проверяет наличие позиции и использует controller.position.
Gesture test тянет содержимое, взаимодействие с thumb пока не проверяет.
Recommendation: Дать каждой паре Scrollbar/ScrollView отдельный один и тот же
ScrollController с корректным lifecycle/dispose; проверить thumb drag.
Disposition: fixed with evidence. Implementer перевёл _Detail в ConsumerStatefulWidget,
создал два отдельных контроллера в State и dispose; каждая пара Scrollbar/ScrollView
получает один controller. Новый тест проверяет, что controller.positions.single
совпадает с ScrollPosition нужной области. Reviewer проверил итоговый source diff.

## Verification

Cwd /Users/verliiar/sobrano_frontend. macOS, Flutter 3.50.1 / Dart 3.14.0.

- Собственный git diff и чтение untracked task: PASS, scope ограничен поручением.
- Собственный git diff --check: PASS на итоговом implementation/docs diff.
- Собственный scoped dart format --output=none --set-exit-if-changed: PASS,
  2 файла, 0 изменений после итогового format implementer. Промежуточный FAIL
  после вставки pumpAndSettle исправлен.
- Прочитан analyzer evidence /tmp/sobrano-scroll-analyze.log: 42 info SDK
  deprecations, ошибок/warnings не обнаружено; analyzer reviewer не повторял.
- Обычный flutter test: evidence FAIL при открытии localhost socket до тестов.
- Прочитан финальный /tmp/sobrano-scroll-host.log: 33 passed, 0 failed.
  Новый gesture test и оба production route tests PASS; итоговая fixture
  загружает длинные canonical/summary до построения UI в real async,
  затем проверяет ScrollController каждой пары и независимые offsets.
  Reviewer host suite самостоятельно не запускал.
- Runtime iPhone/Simulator, VoiceOver и scrollbar thumb drag: NOT RUN reviewer.
- Pubspec/lock diff отсутствует; host suite использует generated package_config
  с SDK-pinned transitive packages, отличающимися от исходного lock. Reviewer
  не считает это проверкой на точном исходном lock или физическом iPhone.

## Strengths and residual risk

TranscriptView сохраняет lazy SliverList, исходный текст/таймкоды не меняются.
Новые viewport ограничены высотой и не требуют изменения API/permissions.
Открытых production findings нет. Финальный test race устранён preload fixture до построения UI; suite PASS.
Итоговые task/plan/registry прочитаны: status review согласован, accepted не назначен;
ограничения sandbox и generated package_config при SDK 3.50.1 указаны честно.
Coordinator синхронизирует отметки review complete, reserved→created и .26 в
selected_tasks плана после сохранения этого отчёта. Это учётная синхронизация,
не дополнительный implementation scope. Локальные ссылки task/plan/review
разрешаются в существующие файлы. Actionable findings открытых нет.
Review не выставляет accepted и не разрешает публикацию.
