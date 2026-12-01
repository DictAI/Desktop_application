---
id: TASK-FE-002.27
plan: PLAN-FE-002
title: "Объединить соседние реплики одного спикера в интерфейсе"
status: review
owner: /root
depends_on: []
scope: ["lib/features/results/presentation/transcript_view.dart", "test/features/results/ios_transcript_test.dart", "docs/ai/tasks/TASK-FE-002.27.md"]
planned_paths: ["docs/ai/tasks/TASK-FE-002.27.md"]
implementation_selected: true
---

# TASK-FE-002.27: Объединение соседних реплик

## Goal

Соседние сегменты одного известного спикера отображаются единым блоком:
имя один раз, текст через пробел, общий временной интервал.

## Context

Прямое поручение пользователя 2026-12-01 после согласованного описания поведения.
[План](../plans/PLAN-FE-002.md), [реестр](../active-plan.md).
База git c65973b плюс исходный dirty snapshot, сохранённый в
/tmp/sobrano-merge-baseline/baseline.patch и status.txt. До начала текущей задачи
уже были изменения TASK-FE-002.26, analysis_options, iOS project/Podfiles,
pubspec.lock и untracked settings/swiftpm; они сохраняются и не входят в scope.

## Acceptance criteria

- [x] Соседние одинаковые speaker ID объединены, имя показано один раз.
- [x] Другой спикер разрывает блок; совпадение labels не объединяет разные ID.
- [x] UNKNOWN не считается идентичностью человека, остаётся отдельными репликами.
- [x] Интервал от первого startUs до максимального endUs группы; overlap сохранён.
- [x] DTO/исходные сегменты, API и экспорт не изменены.
- [x] Проверки текста, UTF-16, длинных групп, обновления данных и selection прошли.
- [x] Независимое review завершено.

## Implementation notes

Единственный writer /root. Индексы групп и смещений ссылаются на исходные
сегменты. Текст группы целиком не собирается: только видимые chunks до 4097
UTF-16 units (базовый шаг 4096), с коррекцией surrogate pair. Chunk заголовка показывает имя и
общий интервал; последующие chunks показывают Continued и продолжают тот же
визуальный блок. Accessibility label сохраняет identity/time у каждого chunk.

## Verification

Cwd /Users/verliiar/sobrano_frontend, macOS; существующая scratch SDK-копия
/tmp/sobrano-auth.lMaiEMay/flutter, Flutter 3.50.1 / Dart 3.14.0.
Используется текущий prepared package_config, зависимости/lock не изменяются.
Запланированы scoped format, analyze --no-pub, detail + transcript suites через
существующий альтернативный host runner, git diff --check и review.
Обычный flutter test ранее не запускал тесты из-за sandbox localhost socket;
не просим ослабления ограничений, используется host runner с Automated binding.

| Command / scenario | Actual | Status | Limitation |
|---|---|---|---|
| `dart format --output=none --set-exit-if-changed lib/features/results/presentation/transcript_view.dart test/features/results/ios_transcript_test.dart` | 2 files, 0 changed | PASS | Только изменённый Dart scope |
| `flutter analyze --no-pub` | 42 info SDK deprecation; errors/warnings отсутствуют | PASS | Exit 1 из-за info, не claims «no issues» |
| `flutter build bundle --no-pub --debug --target=/tmp/sobrano_scroll_tests.dart --asset-dir=/tmp/sobrano_merge_bundle` | Bundle собран | PASS | Scratch runner объявляет suites через test_api Declarer |
| `FLUTTER_TEST=true /tmp/sobrano-auth.lMaiEMay/flutter/bin/cache/artifacts/engine/darwin-x64/flutter_tester --non-interactive --disable-observatory --flutter-assets-dir=/tmp/sobrano_merge_bundle /tmp/sobrano_merge_bundle/kernel_blob.bin` | 37 passed, 0 failed | PASS | Automated binding; VM service socket denied, тесты выполнены без этого транспорта |
| `git diff --check` | Whitespace errors отсутствуют | PASS | Новые task/review прочитаны отдельно |
| Сравнение baseline.patch с текущим diff вне scope | Pre-existing source/config/platform diffs совпадают | PASS | Учётные файлы дополнены .27 |
| iPhone / Simulator smoke | Не запускался | NOT RUN | UI-only change, runtime не заявляется |

Логи: /tmp/sobrano-merge-host.log, /tmp/sobrano-merge-build.log,
/tmp/sobrano-merge-analyze.log. SDK/lock/config остаются исходными для этого
поручения; текущий prepared config может отличаться от lock, как описано в .26.
Проверки не являются воспроизведением на точном исходном lock другом SDK.

## Result

Реализация в transcript_view.dart; тесты в ios_transcript_test.dart.
Проверки завершены: 37 passed, 0 failed в detail+transcript suites, включая
4 новых widget tests, 10 тысяч отдельных реплик, 10 тысяч реплик одного
спикера, canonical 50 MiB, UTF-16, selection/copy, narrow/landscape text scale 2,
обновление renderer, отдельную прокрутку и production routes.
Первый прогон выявил invalid test fixtures (unused speakers и недопустимое
перекрытие реплик одного known speaker); исправлены только fixtures по текущей
валидации DTO, после чего полный повторный прогон PASS.
iPhone/Simulator smoke NOT RUN. Длинный монолог выделяется по chunks,
как ранее длинный одиночный сегмент; глобальное выделение всей записи не добавлялось.
Независимый [review](../reviews/REVIEW-FE-002.27-01.md) завершено; открытых findings нет.
Accepted не выставляется; commit/push не выполнялись.
