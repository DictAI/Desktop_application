---
id: TASK-FE-002.26
plan: PLAN-FE-002
title: "Отдельная прокрутка транскрипта и суммаризации"
status: review
owner: /root
depends_on: []
scope: ["lib/features/results/presentation/result_detail_screen.dart", "test/features/results/ios_result_detail_test.dart", "docs/ai/tasks/TASK-FE-002.26.md"]
planned_paths: ["docs/ai/tasks/TASK-FE-002.26.md"]
implementation_selected: true
---

# TASK-FE-002.26: Отдельная прокрутка транскрипта и суммаризации

## Goal

Обе секции результата имеют отдельную вертикальную прокрутку.

## Context

Прямое поручение пользователя 2026-12-01. База `c65973b`, исходный git status чистый.
[План](../plans/PLAN-FE-002.md), [реестр](../active-plan.md).
Контракт, данные, разрешения платформ и зависимости не входят в scope.

## Acceptance criteria

- [x] Суммаризация ограничена по высоте и прокручивается независимо.
- [x] Транскрипт имеет отдельный viewport с ленивым SliverList.
- [x] Widget test проверяет независимость обеих секций и страницы на 320×568 с text scale 2.
- [x] Независимый review завершён, результаты и ограничения зафиксированы.

## Implementation notes

Coordinator /root единолично пишет реализацию, тест, карточку, план и реестр.
Summary viewport до 45% доступной высоты, в пределах 200–480 logical px;
Transcript viewport 55%, в пределах 240–600. Внешняя прокрутка сохраняет
доступ к заголовкам, плееру, экспорту и RefreshIndicator. Внутренние scroll views
имеют primary:false и собственные ScrollController с dispose; обе пары
Scrollbar/ScrollView используют один controller. Pull-to-refresh реагирует на внешнюю прокрутку.
Scrollbar показывает положение при взаимодействии. TranscriptView не менялся.

## Verification

Cwd: /Users/verliiar/sobrano_frontend. macOS; Flutter 3.50.1 / Dart 3.14.0,
SDK-копия /tmp/sobrano-auth.lMaiEMay/flutter; analytics suppressed.

| Command / scenario | Actual | Status | Limitation |
|---|---|---|---|
| `dart format --output=none --set-exit-if-changed lib/features/results/presentation/result_detail_screen.dart test/features/results/ios_result_detail_test.dart` | 2 files, 0 changed | PASS | SDK path выше |
| `flutter analyze --no-pub` | 42 info deprecated material imports; ошибок и warnings нет | PASS | Existing SDK deprecations, exit 1 из-за info |
| `flutter test --no-pub test/features/results/ios_result_detail_test.dart test/features/results/ios_transcript_test.dart` | Runner не может bind 127.0.0.1 | NOT RUN | Sandbox socket restriction; тесты не стартовали |
| `flutter build bundle --no-pub --debug --target=/tmp/sobrano_scroll_tests.dart --asset-dir=/tmp/sobrano_scroll_bundle` | Собран альтернативный host runner | PASS | Scratch runner объявляет suites через test_api Declarer |
| `FLUTTER_TEST=true /tmp/sobrano-auth.lMaiEMay/flutter/bin/cache/artifacts/engine/darwin-x64/flutter_tester --non-interactive --disable-observatory --flutter-assets-dir=/tmp/sobrano_scroll_bundle /tmp/sobrano_scroll_bundle/kernel_blob.bin` | 33 passed, 0 failed | PASS | Automated binding, не штатный flutter test transport; VM service socket недоступен, сами тесты выполнены |
| `git diff --check` | Whitespace errors нет | PASS | Новые документы дополнительно прочитаны |
| iPhone / Simulator smoke | Не запускался | NOT RUN | Изменён только Dart UI |

Подготовка окружения: `flutter pub get --offline` создал package_config,
но завершился ошибкой записи pub-cache active_roots. SDK 3.50.1 разрешил семь
SDK-pinned transitive packages иначе, чем lock; изменение lock восстановлено,
итоговый pubspec/lock не изменён. Проверки используют этот generated config,
поэтому не доказывают запуск на точном исходном lock/другом SDK.
Исходный Flutter wrapper также не мог писать engine stamp вне sandbox;
использована существующая scratch-копия той же версии SDK.

Первый новый тест требовал pump после ensureVisible и загрузку fixture в
real async до widget mount; после исправления gesture и controller assertions
прошли. Unit/widget suites включают 10 тысяч реплик, canonical 50 MiB,
UTF-16, выделение/копирование, narrow/landscape text scale 2, empty/error и routes.


## Result

Изменены result_detail_screen.dart и ios_result_detail_test.dart. Новая проверка
использует длинные синтетические тексты. Реальный iPhone/simulator smoke NOT RUN.
Независимый [review](../reviews/REVIEW-FE-002.26-01.md): /root/result_scroll_review.
Найденное замечание о controller Scrollbar исправлено; review завершён,
открытых findings нет.
Логи проверок: /tmp/sobrano-scroll-host.log, /tmp/sobrano-scroll-analyze.log.
Diff доступен через git diff относительно c65973b; новые task/review файлы untracked.
Приёмка пользователя отсутствует; commit/push не выполнялись.
