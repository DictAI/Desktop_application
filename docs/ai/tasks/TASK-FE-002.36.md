---
id: TASK-FE-002.36
plan: PLAN-FE-002
title: "Устранить ITMS-90683 без фиктивных permission descriptions"
status: review
owner: /root
depends_on: []
scope:
  - "ios/Podfile"
  - "ios/Podfile.lock"
  - "pubspec.yaml"
  - "pubspec.lock"
  - "ios/Runner.xcodeproj/project.pbxproj"
  - "ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme"
  - "ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved"
  - "ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
  - "tools/audit_ios_permissions.py"
  - "test/core/config/ios_permission_dependencies_test.dart"
  - "docs/testing/IOS_ITMS_90683.ru.md"
  - "docs/ai/tasks/TASK-FE-002.36.md"
  - "docs/ai/reviews/DIFF-FE-002.36.patch"
  - "docs/ai/reviews/REVIEW-FE-002.36-01.md"
planned_paths:
  - "tools/audit_ios_permissions.py"
  - "test/core/config/ios_permission_dependencies_test.dart"
  - "docs/testing/IOS_ITMS_90683.ru.md"
  - "docs/ai/tasks/TASK-FE-002.36.md"
  - "docs/ai/reviews/DIFF-FE-002.36.patch"
  - "docs/ai/reviews/REVIEW-FE-002.36-01.md"
---

# TASK-FE-002.36: ITMS-90683

## Goal

Исключить неиспользуемые camera/location/photo API и DK media dependencies из
release Sobrano, сохранив микрофон, background audio, playback и Files WAV import.
Не добавлять фиктивные NS*UsageDescription. Backend, дизайн, auth/deletion вне scope.

## Context

Полный scope выбран пользователем 2026-12-08. file_picker8.3.7 из pubspec.lock:
SwiftPM Package.swift безусловно включает PICKER_MEDIA и DKImagePickerController;
его Package.swift тянет DKCamera, DKPhotoGallery, TOCropViewController и image libs.
Исходная archive1.0.0(2) содержит CLLocationManager/PHPhotoLibrary/UIImagePickerController
и DKCameraLocationManager. Существующий Podfile.lock не содержит file_picker,
потому что он установлен через SPM. Pod::PICKER_MEDIA=false применим только к
podspec. Flutter3.50.1 поддерживает project flutter.config.enable-swift-package-manager=false
; оставшаяся SPM integration и её Prepare pre-action удалены, чтобы Xcode не
резолвил старый граф.
Используем существующие CocoaPods, media/audio picker=false, document picker=true.
Версии Dart plugins не обновлять. Ручная release подпись X82582LS2M/com.dictai.app/
Apple Distribution/Sobrano App Store неизменна. Baseline /tmp/sobrano-90683-baseline.

## Acceptance criteria

- [x] Установленные native sources и исходный release binary объясняют все три ITMS-90683.
- [x] Неиспользуемые DK/media зависимости и sensitive references отсутствуют в новой release app.
- [x] Info.plist не получает фиктивных разрешений; mic/background declarations неизменны.
- [x] Files import остаётся UIDocumentPicker/FileType.custom WAV; record/playback не изменены.
- [x] Bundle/team/manual signing/certificate/profile сохранены точно.
- [x] Flutter analyze/test и native release iOS build выполнены; ограничения не выданы за PASS.
- [ ] Полный Flutter test suite без failures (949PASS/1 unchanged auth failure).
- [ ] Физический iPhone: mic/background/playback/Files smoke.
- [x] Независимое read-only review завершено, actionable findings отсутствуют; учёт синхронизирован.

## Implementation notes

Один writer /root, reviewer только read-only. Pubspec config делает Podfile knobs
эффективными; CocoaPods lock обновляется только по уже pinned Flutter packages.
Generated registrants/pub cache не патчить. Existing Runner SPM bridge удалён вместе с package references/pre-action/старыми pins. Артефакты build не коммитить.
Проверить archive/IPA через nm/strings/otool + dependency graph; наличие только
AVCaptureDevice недостаточно для camera finding, так как он используется микрофоном.

## Verification

Полная матрица/причины/команды/артефакты:
[IOS_ITMS_90683.ru.md](../../testing/IOS_ITMS_90683.ru.md).

| Command / scenario | Cwd / environment | Actual | Status | Limitation |
|---|---|---|---|---|
| Flutter analyze --no-pub --no-fatal-infos | frontend,Flutter3.50.1 | 0errors/warnings,48SDK info | PASS | Flags явно указаны |
| Flutter test full / targeted | same | 949/1 full;63/0 targeted, config final3/0 | FAIL / PASS | Existing unchanged320px auth fixture overflow outside native scope |
| Native Pods / Runner Release build | Xcode27.2,arm64,iOS15+ | BUILD SUCCEEDED | PASS | CLI flutter build ipa initial workspace attempt FAIL environment |
| Native archive/export | same,manual signing | ARCHIVE SUCCEEDED / EXPORT SUCCEEDED | PASS | No upload |
| Full app binary audit / codesign | archive + exportedIPA3 | 10images,0sensitive markers;signature same cert/profile | PASS | Apple scanner/device smoke NOT RUN |
| Independent read-only review | /root/ios_privacy_review | source/config/new archive/exportIPA/signature/profile audit PASS, no actionable findings | PASS | Report .36-01; полный suite reviewer не повторял |

## Result

Source changes: Podfile, Podfile.lock, pubspec.yaml, Runner project/scheme,
obsolete SPM lock removal; audit tool/config test + task/plan/review docs.
file_picker8.3.7 остаётся pinned, document-only CocoaPods path реально скомпилирован.
Новая signed App Store IPA: build/ios/itms-90683/ipa/Sobrano-1.0.0-3.ipa.
Certificate и embedded profile совпадают с исходной IPA2 побайтово.
Info.plist, microphone/background/Files bridges, Dart app code, version locks
и все прежние unrelated изменения сохранены. Фиктивных разрешений нет.
Full Flutter suite пока не PASS из-за воспроизводимого неизменённого auth320px UI case.
Реальный iPhone/Apple validation NOT RUN. Status review, не verified/accepted.
Commit/push/upload не выполнялись. Независимый reviewer подтвердил exportedIPA/signature/profile checks, actionable findings нет.
