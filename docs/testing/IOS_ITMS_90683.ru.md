# Sobrano: ITMS-90683 — 2026-12-08

TASK-FE-002.36. Исходный dirty checkout (auth/deletion/icon/signing) сохранён в
`/tmp/sobrano-90683-baseline/files`; старый IPA1.0.0(2) сохранён отдельно.
Backend, дизайн, Dart app code и Info.plist не менялись.

## Причина всех трёх ошибок

Installed/pinned file_picker **8.3.7** имеет разные native manifests:

| Источник | Наблюдение |
|---|---|
| `file_picker/ios/file_picker/Package.swift` | Безусловные PICKER_MEDIA/AUDIO/DOCUMENT и DKImagePickerController dependency |
| DKImagePickerController4.3.9 `Package.swift` | Включает DKCamera, DKPhotoGallery, TOCropViewController; далее SDWebImage/SwiftyGif |
| DKCamera `DKCameraLocationManager.swift:22` | CLLocationManager.requestWhenInUseAuthorization → NSLocationWhenInUseUsageDescription |
| DKCamera / DKImageExtensionCamera.swift | AVCaptureDevice camera capture + UIImagePickerController → NSCameraUsageDescription |
| DKPhotoGallery `DKPhotoBaseImagePreviewVC.swift:75`, DKImagePickerController | PHPhotoLibrary.requestAuthorization / gallery picker → NSPhotoLibraryUsageDescription |
| Исходная Runner.app1.0.0(2) | nm/bytes содержат все три API и DK классы/resources; negative-control audit FAIL35 |

Sobrano использует только `FileType.custom`, `allowedExtensions: ['wav']` в
`lib/features/record/data/ios_wav_import.dart`: это **UIDocumentPicker / Files**.
Наличие неиспользуемого кода в бинарнике объясняет ITMS-90683 без запроса этих
разрешений приложением. Фиктивные privacy descriptions не добавлялись.

## Изменения

- `pubspec.yaml`: project `flutter.config.enable-swift-package-manager: false`.
  Dart package versions и `pubspec.lock` неизменны. Сейчас Flutter3.50.1 поддерживает
  этот opt-out; будущая отмена CocoaPods требует отдельной миграции.
- `ios/Podfile`: Pod::PICKER_MEDIA=false, PICKER_AUDIO=false, PICKER_DOCUMENT=true.
  Audio flag здесь означает Apple Music picker, а не микрофон/AVPlayer/Files audio.
- `ios/Podfile.lock`: file_picker и остальные ранее SwiftPM plugins подключены через
  CocoaPods, всего8 pods; DKCamera/DKImagePickerController/DKPhotoGallery/TOCrop/
  SDWebImage/SwiftyGif отсутствуют. Local installed file_picker.podspec.json имеет
  только Flutter dependency и GCC_PREPROCESSOR_DEFINITIONS=PICKER_DOCUMENT=1.
- `ios/Runner.xcodeproj/project.pbxproj`: удалены только FlutterGeneratedPluginSwiftPackage
  framework/product/package/file references; CocoaPods добавил актуальные phases/resources.
- `ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme`: убран SwiftPM Prepare
  Flutter Framework pre-action. Обычные Flutter Build/Thin Binary phases сохранены.
- `ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved`: удалён устаревший DK
  lock; generated project-level lock тоже очищен. Pub cache / registrants не патчились.
- `tools/audit_ios_permissions.py`: проверка **всех Mach-O images** готовой .app,
  native sensitive markers/resources, наличия Files/mic/playback и реальных plist keys.
- `test/core/config/ios_permission_dependencies_test.dart`: три config/dependency/privacy
  regression checks. Новые packages не добавлены.
- Учёт: active-plan, PLAN-FE-002, TASK-FE-002.36, review/diff и этот документ.

Pod::PICKER_MEDIA=false работает именно в podspec8.3.7; для его SwiftPM Package.swift
он бесполезен. Поэтому одного изменения Podfile было бы недостаточно.
Официальные источники: [Flutter project config](https://docs.flutter.dev/tools/pubspec#config-field),
[file_picker setup](https://github.com/miguelpruivo/flutter_file_picker/wiki/Setup).
Сверка сделана с установленными native sources, а не с latest API.

## Подпись и сохранность

Все Release build settings CODE_SIGN/DEVELOPMENT_TEAM/PROVISIONING/PRODUCT_BUNDLE_IDENTIFIER
равны baseline: Manual, com.dictai.app, TeamX82582LS2M, прежний distribution selector,
Sobrano App Store. Для native command использована та же Apple Distribution identity.
Info.plist побайтово неизменён: реальный NSMicrophoneUsageDescription и background audio
сохранены. AudioSessionBridge, DocumentExportBridge, ios_wav_import.dart, app Dart source
и pubspec.lock также совпадают с baseline. Существующий Gateway передан в build defines
без изменения URL; никакие secrets/backend файлы не читались.

Сертификат (public leaf DER) оригинальной IPA2 и экспортированной IPA3 **одинаков**:
SHA256 `4fcf41258b1e90fdddace2c5fea2f3dd0b7d79d0ef128fb7a8e841b68f8ae3bf`.
Embedded provisioning profile совпадает побайтово; его имя Sobrano App Store и TeamX82582LS2M.
`codesign --verify --deep --strict` PASS. Private keys не экспортировались.

## Артефакты

- IPA: `build/ios/itms-90683/ipa/Sobrano-1.0.0-3.ipa` (примерно9MB).
- SHA256 IPA: `b008b7a9d682b271a1d8efc95e4fb2c021f5c53d655627974f00078d9259978b`.
- Archive: `build/ios/itms-90683/archive/Sobrano.xcarchive`.
- ExportOptions/DistributionSummary/Packaging.log — рядом с новой IPA.
- Оригинальный `build/ios/ipa/Sobrano.ipa` оставлен без изменений (build2).
- Временные native build outputs перенесены из ios/build в ignored root
  `build/ios/itms-90683/native-build`; они не попадают в предлагаемый Git diff.

Артефакты сохранены локально. Commit/push/Transporter upload/deployment не выполнялись.
Build number3 передан build flag; исходный pubspec version не повышался автоматически.

## Verification

Cwd `/Users/verliiar/web_dict_ai`, macOS/Xcode27.2/iPhoneOS27.2 SDK,
Flutter3.50.1/Dart3.14.0 (подготовленная writable копия того же SDK в /tmp).
Flutter flags `--suppress-analytics --no-version-check`, CI=true. BotDetector source
проверен: CI предотвращает optional Azure metadata query. Nested Xcode Flutter
получает FLUTTER_SUPPRESS_ANALYTICS=true (NoOpAnalytics), без записи вне sandbox.

| Команда / сценарий | Actual | Status | Ограничение |
|---|---|---|---|
| `flutter pub get --offline` | Existing Dart lock/version unchanged | PASS | Native manager config regenerated |
| `pod install --no-repo-update` | 8pods, media/audio omitted, document enabled | PASS | CocoaPods1.16.2; custom xcconfig warning существующий, app release реально собран |
| `flutter analyze --no-pub --no-fatal-infos` | 0errors/warnings,48 existing SDK Material info | PASS | --no-fatal-infos явно |
| `flutter test --no-pub --reporter expanded` | 949PASS/1FAIL | FAIL | Unchanged email_activation_screen_test:320px/large text/keyboard cancellation dialog overflow172px |
| Isolated standard test того же320px case | FAIL воспроизводится | FAIL | Auth/UI source и fixture равны baseline, вне native privacy scope; не исправлялись |
| Targeted standard Flutter config/import/capture/player tests | 63PASS/0FAIL | PASS | Config3, WAV import18, capture22, player20 |
| Final config rerun | 3PASS/0FAIL | PASS | После усиления anti-SPM guard |
| `flutter build ipa --release --no-pub --build-name=1.0.0 --build-number=3 ...` | Initial workspace/cache environment errors | FAIL | Успешные native build/archive/export ниже отдельно, не выдаются за этот CLI PASS |
| Native Pods Release arm64 build | BUILD SUCCEEDED | PASS | xcodebuild -project Pods.xcodeproj -scheme Pods-Runner |
| Native Runner Release arm64 build | BUILD SUCCEEDED | PASS | xcodebuild -project Runner.xcodeproj, explicit writable caches/manual signing |
| Native Runner archive + `xcodebuild -exportArchive` | ARCHIVE SUCCEEDED / EXPORT SUCCEEDED | PASS | Same manual ExportOptions, no upload/provisioning updates |
| `python3 tools/audit_ios_permissions.py <new archive .app>` и `<extracted new IPA .app>` | PASS10 Mach-O images/0forbidden markers/resources | PASS | Static Apple API audit; не Apple server scan |
| nm/otool newly compiled native frameworks | UIDocumentPicker/AVCaptureDevice(audio)/AVPlayer retained; no DK/Photos/Location/camera refs | PASS | Native object/dynamic symbols, не hardware smoke |
| codesign + original/new leaf cert/profile equality | PASS, same Apple Distribution cert and profile | PASS | Local verification |
| Format/Python syntax/plist/diff/scopes/baseline | PASS, только14 selected paths изменены; signing/Info/Dart source/oldIPA сохранены | PASS | Native artifacts перенесены в ignored build |
| Independent read-only review | Config3, native source/framework/archive/exportIPA/signature/profile checks PASS; no actionable findings | PASS | Full suite reviewer не повторял |
| Real iPhone mic/background/playback/Files + Transporter reupload | Не запускались | NOT RUN | Нужен physical smoke/новая загрузка владельцем |

### Native build commands

Рабочий fallback обошёл недоступный workspace parser, не меняя signing/project identity:

```sh
CI=true xcodebuild -project ios/Pods/Pods.xcodeproj -scheme Pods-Runner \
  -configuration Release -sdk iphoneos -destination generic/platform=iOS \
  -derivedDataPath /tmp/sobrano-90683-derived build CODE_SIGNING_ALLOWED=NO \
  CLANG_MODULE_CACHE_PATH=/tmp/sobrano-90683-clang-cache \
  SWIFT_MODULE_CACHE_PATH=/tmp/sobrano-90683-swift-cache
```

Runner: `xcodebuild -project ios/Runner.xcodeproj -scheme Runner -configuration Release
-sdk iphoneos -destination generic/platform=iOS -derivedDataPath /tmp/sobrano-90683-derived`
с action build/archive, теми же cache paths и `BUILD_DIR=$PWD/ios/build`.
Для archive также BUILT_PRODUCTS_DIR/PODS_CONFIGURATION_BUILD_DIR указывали на
`$PWD/ios/build/Release-iphoneos`, чтобы использовать уже собранные Pods.
Native command settings: FLUTTER_SUPPRESS_ANALYTICS=true, CODE_SIGN_STYLE=Manual,
DEVELOPMENT_TEAM=X82582LS2M, CODE_SIGN_IDENTITY=Apple Distribution,
PROVISIONING_PROFILE_SPECIFIER=Sobrano App Store. Это временные command-line values,
постоянные Release signing settings не изменены.
Export: `xcodebuild -exportArchive -archivePath <new.xcarchive> -exportOptionsPlist
<original manual ExportOptions.plist> -exportPath build/ios/itms-90683/ipa`.

## Review и оставшиеся проверки

Reviewer /root/ios_privacy_review полностью read-only, не писал реализацию.
[Финальный review](../ai/reviews/REVIEW-FE-002.36-01.md) завершён без actionable findings.
Одна заметка о статусах task/plan синхронизирована. Accepted не выставляется.
Новый IPA локально больше не содержит источников трёх ITMS-90683. Приёмку Apple
можно подтвердить только после новой загрузки: здесь Transporter не запускался.
Непрошедший full test связан с существующим 320px auth UI, который поручение
запрещает менять. Physical iPhone smoke остаётся отдельно от native/static checks.
