---
id: REVIEW-FE-002.36-01
task_ids: [TASK-FE-002.36]
reviewer: /root/ios_privacy_review
mode: read-only
status: reviewed
---

# REVIEW-FE-002.36-01

## Scope

Независимый read-only review 2026-12-08. Reviewer не писал реализацию, тесты,
конфигурацию или документы. Отчёт сохраняет coordinator /root по финальному
сообщению reviewer. База — dirty snapshot `/tmp/sobrano-90683-baseline/files`.
Предыдущие auth/deletion/icon/signing изменения не относятся к данному diff.

Reviewed snapshot [diff](DIFF-FE-002.36.patch) SHA256:
`b136737d0ea31cfa9d3cdaa218599acd78a564fb29baed5f7ec77c89d5fb2167`.
После signoff coordinator только синхронизировал task/plan/registry статус review,
записал завершение review в матрице и создал этот отчёт. Source/test/binary не менялись.
Final diff SHA256 (без этого отдельно предоставленного отчёта): `1348dd576d41f0c38ecfed36da32a22d0cef768a844474bc322f683b40f3059a`.

Проверены Podfile/lock, установленный file_picker8.3.7 podspec и Package.swift,
его DK native graph, project/scheme SwiftPM removal, build/binary audit tool,
новые regression tests, scopes/plan и доказательства сохранности подписи.

## Findings

Открытых actionable findings нет. Дословный итог reviewer:
«Независимый read-only review TASK-FE-002.36 завершён. Открытых actionable findings нет».

Reviewer заметил рассинхронизацию PLAN-FE-002 (in_progress) и task (review),
а также reserved review ID до записи отчёта. Coordinator синхронизировал записи.
Это учётная корректировка; source findings и изменения вне выбранного scope отсутствуют.

Рекомендации verification выполнены: task-generated ios/build перенесён в ignored
root build; public leaf certificate сравнивался с исходной **IPA**, а не только
с архивом; финальный экспорт проверен отдельно от native framework proof.

## Verification

| Кто / проверка | Actual | Status | Ограничение |
|---|---|---|---|
| Reviewer: actual standard config test | 3PASS/0FAIL | PASS | CI=true, pinned Flutter |
| Reviewer: original archive negative-control audit | FAIL35, найдены CLLocationManager/PHPhotoLibrary/UIImagePickerController | PASS | Ожидаемая детекция исходных трёх ошибок |
| Reviewer: native file_picker Release arm64 nm/otool | Files UIDocumentPicker сохранён, нет DK/Photos/Location/camera/media-picker refs | PASS | Не hardware smoke |
| Reviewer: new signed archive binary audit | 10Mach-O/0forbidden markers, version1.0.0(3) | PASS | Local static scan |
| Reviewer: exported IPA unpack + audit | 10Mach-O/0forbidden markers | PASS | Apple scanner отдельно |
| Reviewer: codesign deep/strict; original/new leaf DER/profile bytes | Всё совпадает с исходной IPA2 | PASS | Private keys не экспортировались |
| Reviewer: Release signing config / Info.plist / Dart source / audio/Files bridges / pubspec.lock baseline hashes | Unchanged | PASS | Generated native manager outputs меняются ожидаемо |
| Reviewer: git diff --check / scopes / matrix limits | PASS | PASS | Final status text записан coordinator |
| Author evidence read by reviewer: analyze/selected tests/full tests | Analyze0errors/warnings48SDK info; selected63/0; full949/1 | PASS / FAIL | Full suite reviewer повторно не запускал; неизменённый auth320px failure вне scope |
| Physical iPhone / Transporter / Apple validation | Не запускались | NOT RUN | Нельзя объявить App Store accepted |

Evidence: `/tmp/sobrano-90683-review-export-audit.json`,
`/tmp/sobrano-90683-review-release-audit.json`, `/tmp/sobrano-90683-review-test.log`.

IPA `build/ios/itms-90683/ipa/Sobrano-1.0.0-3.ipa` SHA256:
`b008b7a9d682b271a1d8efc95e4fb2c021f5c53d655627974f00078d9259978b`.
Certificate SHA256:
`4fcf41258b1e90fdddace2c5fea2f3dd0b7d79d0ef128fb7a8e841b68f8ae3bf`.

## Strengths and residual risk

CocoaPods configuration реально исключает media chain; одного Podfile flag при
старом SwiftPM graph было бы недостаточно. Ложные purpose descriptions не добавлены.
Подтверждена сохранность mic/background declarations, Files/native recording/playback.
Ручная подпись com.dictai.app/TeamX82582LS2M/Apple Distribution/Sobrano App Store
не изменена; совпадение cert/profile доказано побайтово на экспортированной IPA.

Full test949/1 не скрыт за selected63/0. Остались unrelated auth320px failure,
physical iPhone smoke и реальная загрузка владельцем. Review не означает verified
или accepted. Commit/push/upload не выполнялись.
