import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('document-only file_picker switches cannot be bypassed by SwiftPM', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      pubspec,
      matches(
        RegExp(
          r'^  config:\n    enable-swift-package-manager: false$',
          multiLine: true,
        ),
      ),
    );
    expect(
      File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
      isNot(contains('FlutterGeneratedPluginSwiftPackage')),
    );
    expect(
      File(
        'ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme',
      ).readAsStringSync(),
      isNot(contains('Run Prepare Flutter Framework Script')),
    );
    final podfile = File('ios/Podfile').readAsStringSync();
    for (final (name, value) in [
      ('MEDIA', 'false'),
      ('AUDIO', 'false'),
      ('DOCUMENT', 'true'),
    ]) {
      expect(
        podfile,
        matches(RegExp('^Pod::PICKER_$name = $value\$', multiLine: true)),
      );
    }
    final import = File(
      'lib/features/record/data/ios_wav_import.dart',
    ).readAsStringSync();
    expect(import, contains('type: FileType.custom'));
    expect(import, contains("allowedExtensions: const ['wav']"));
  });

  test(
    'native lock preserves recording/playback/Files without the DK stack',
    () {
      final lock = File(
        'ios/Podfile.lock',
      ).readAsStringSync().split('DEPENDENCIES:').first;
      final pods = RegExp(
        r'^  - ([^ (:]+)',
        multiLine: true,
      ).allMatches(lock).map((match) => match[1]!).toSet();
      expect(
        pods,
        containsAll(['file_picker', 'record_darwin', 'audioplayers_darwin']),
      );
      expect(
        pods.where(
          (name) =>
              name.startsWith('DK') ||
              [
                'TOCropViewController',
                'SDWebImage',
                'SwiftyGif',
              ].contains(name),
        ),
        isEmpty,
      );
    },
  );

  test('Sobrano declares actual microphone/background audio usage only', () {
    final info = File('ios/Runner/Info.plist').readAsStringSync();
    for (final key in [
      'NSCameraUsageDescription',
      'NSLocationWhenInUseUsageDescription',
      'NSPhotoLibraryUsageDescription',
      'NSPhotoLibraryAddUsageDescription',
    ]) {
      expect(info, isNot(contains('<key>$key</key>')));
    }
    expect(info, contains('<key>NSMicrophoneUsageDescription</key>'));
    expect(info, contains('<key>UIBackgroundModes</key>'));
    expect(info, contains('<string>audio</string>'));
  });
}
