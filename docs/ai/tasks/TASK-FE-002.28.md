---
id: TASK-FE-002.28
plan: PLAN-FE-002
title: "Название и иконка Sobrano для iOS"
status: review
owner: /root
depends_on: []
scope: ["ios/Runner/Info.plist", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@1x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@3x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@1x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@2x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@3x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@1x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@2x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@3x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@2x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@1x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@2x.png", "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-83.5x83.5@2x.png", "docs/ai/tasks/TASK-FE-002.28.md"]
planned_paths: ["docs/ai/tasks/TASK-FE-002.28.md"]
implementation_selected: true
---

# TASK-FE-002.28: Название и иконка Sobrano

## Goal

Название под иконкой на iPhone Sobrano; иконка точно из присланного изображения.

## Context

Прямое поручение пользователя 2026-12-01.
[План](../plans/PLAN-FE-002.md), [реестр](../active-plan.md).
Исходный dirty diff/status сохранён в /tmp/sobrano-brand-baseline.
Подпись, bundle ID, permissions и чужие изменения платформы вне scope.

## Acceptance criteria

- [x] CFBundleDisplayName и CFBundleName в ios/Runner/Info.plist равны Sobrano.
- [x] AppIcon PNG заменены точным изображением пользователя во всех размерах.
- [ ] iOS Simulator build/smoke подтвердил новое название и иконку.
- [x] Независимое review частичного diff завершено (.28-01).
- [x] Независимое review полного diff завершено (.28-02).

## Implementation notes

Пользователь предоставил локальный sobrano_logo.png (1254×1254, RGB без alpha),
1274235 bytes; изображение визуально совпадает с выбранным. Источник отличается
байтовым размером от Library-копии, использован явно предоставленный локальный файл.
SHA-256: 4fbb3e3562c4b121359ab022923558e71496a9267689abf330d18263f610b30e.
Все 15 уникальных PNG существующего Contents.json получены через sips -z из этого
источника, без обрезки/перерисовки. Contents.json и Xcode app-icon linkage сохранены.
Локальный исходник оставлен нетронутым. Подготовка всех перечисленных variants
производилась из одного источника независимо, включая App Store 1024×1024.
Предыдущий blocker загрузки вложения снят предоставлением локального файла.

## Verification

Cwd /Users/verliiar/sobrano_frontend, macOS.

| Command / scenario | Actual | Status | Limitation |
|---|---|---|---|
| `plutil -lint ios/Runner/Info.plist` | PASS: синтаксис корректен | PASS | Только plist validation |
| PlistBuddy read CFBundleDisplayName/CFBundleName | Sobrano / Sobrano | PASS | Статическая проверка, не installed runtime |
| `git diff --check` | Whitespace errors нет | PASS | Source и новые документы прочитаны |
| Python PNG header/Contents.json validation | Все 15 PNG квадратные, точные размеры, alpha/tRNS отсутствуют | PASS | Статическая проверка |
| `xcrun actool ios/Runner/Assets.xcassets --compile /tmp/sobrano-icon-actool --platform iphoneos --minimum-deployment-target 15.0 --app-icon AppIcon --target-device iphone --target-device ipad --output-partial-info-plist /tmp/sobrano-icon-actool/partial.plist` | Exit 0, Assets.car и primary AppIcon plist созданы | PASS | Xcode 27.2; CoreSimulator warnings не помешали device asset compilation |
| `xcrun simctl list devices available` | CoreSimulatorService connection refused | FAIL | Среда не даёт доступ к сервису Simulator |
| Полная iOS build/smoke | Не запускалась | NOT RUN | Simulator service недоступен; physical iPhone не проверялся |

## Result

Установлены имя Sobrano и 15 вариантов иконки пользователя в AppIcon.appiconset.
Каталог ресурсов скомпилирован actool, plist валиден, размеры/opacity проверены.
Логи: /tmp/sobrano-icon-actool.log, /tmp/sobrano-icon-simulator.log.
Независимый [review частичного diff](../reviews/REVIEW-FE-002.28-01.md) сохранён как история;
[review полного diff](../reviews/REVIEW-FE-002.28-02.md) завершён без findings.
Ограничение: установленное приложение на Simulator/iPhone не проверялось.
Accepted не выставляется; commit/push в этом поручении не выполнялись.
