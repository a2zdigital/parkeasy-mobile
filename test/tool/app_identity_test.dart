import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/app_identity.dart';

// A made-up identity, so this file never holds the real name.
const _identity = AppIdentity(
  displayName: 'Acme Park',
  applicationId: 'com.example.acmepark',
  formerNames: ['Old Name'],
);

const _gradle = '''
android {
    namespace = "com.example.acmepark"
    defaultConfig {
        applicationId = "com.example.acmepark"
    }
}
''';

const _pbxproj = '''
		97C147061CF9000F007C117D /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				PRODUCT_BUNDLE_IDENTIFIER = com.example.acmepark;
				PRODUCT_NAME = "\$(TARGET_NAME)";
			};
			name = Debug;
		};
		331C8088294A63A400263BE5 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				PRODUCT_BUNDLE_IDENTIFIER = com.example.acmepark.RunnerTests;
				TEST_HOST = "\$(BUILT_PRODUCTS_DIR)/Runner.app/Runner";
			};
			name = Debug;
		};
''';

void main() {
  late Directory root;

  void write(String path, String content) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  void edit(String path, String Function(String) change) {
    final file = File('${root.path}/$path');
    file.writeAsStringSync(change(file.readAsStringSync()));
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('app_identity_test');
    generatedFiles(_identity).forEach(write);
    write('pubspec.yaml', 'name: app\n');
    write('lib/main.dart', 'void main() {}\n');
    write('android/app/build.gradle.kts', _gradle);
    write(
      'android/app/src/main/kotlin/com/example/acmepark/MainActivity.kt',
      'package com.example.acmepark\n',
    );
    write('ios/Runner.xcodeproj/project.pbxproj', _pbxproj);
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('a project in step with app_identity.json has no problems', () {
    expect(checkIdentity(root, _identity), isEmpty);
  });

  group('the display name', () {
    test('is found in android, ios, tool and pubspec.yaml', () {
      write('android/app/src/main/AndroidManifest.xml', '<!-- acme park -->');
      write('ios/Runner/Info.plist', '<string>AcmePark</string>');
      write('tool/release.dart', '// Acme Park\n');
      write('pubspec.yaml', 'description: Acme Park\n');

      expect(
        checkTypedNames(root, _identity),
        unorderedEquals([
          contains('android/app/src/main/AndroidManifest.xml:1'),
          contains('ios/Runner/Info.plist:1'),
          contains('pubspec.yaml:1'),
          contains('tool/release.dart:1'),
        ]),
      );
    });

    test('is allowed in the generated files and inside the application ID', () {
      expect(checkTypedNames(root, _identity), isEmpty);
    });

    test('is not looked for in build output, Pods or machine files', () {
      write('android/app/build/out.txt', 'Acme Park');
      write('android/.gradle/cache.txt', 'Acme Park');
      write('android/local.properties', 'Acme Park');
      write('ios/Pods/Target.txt', 'Acme Park');
      write('ios/Flutter/Generated.xcconfig', 'Acme Park');

      expect(checkTypedNames(root, _identity), isEmpty);
    });

    test('is not looked for in git-ignored files, but is in tracked ones', () {
      final init = Process.runSync('git', ['-C', root.path, 'init', '-q']);
      expect(init.exitCode, 0);
      write('.gitignore', 'android/key.properties\n');
      write('android/key.properties', 'storeFile=/keys/acmepark-upload.jks\n');
      write('android/app/signing.txt', 'Acme Park\n');

      expect(checkTypedNames(root, _identity), [
        contains('android/app/signing.txt:1'),
      ]);
    });
  });

  test('a former name is found in any spelling', () {
    write('lib/a.dart', '// old name\n');
    write('ios/Runner/b.swift', '// OLDNAME\n');

    expect(
      checkTypedNames(root, _identity),
      unorderedEquals([
        contains('ios/Runner/b.swift:1 contains a former app name'),
        contains('lib/a.dart:1 contains a former app name'),
      ]),
    );
  });

  group('the application ID', () {
    test('must match the Gradle namespace and applicationId', () {
      edit(
        'android/app/build.gradle.kts',
        (text) => text.replaceFirst(
          'namespace = "com.example.acmepark"',
          'namespace = "com.example.other"',
        ),
      );

      expect(checkApplicationId(root, _identity.applicationId), [
        contains('namespace is com.example.other'),
      ]);
    });

    test('must match the MainActivity package and folder', () {
      File(
        '${root.path}/android/app/src/main/kotlin/com/example/acmepark/MainActivity.kt',
      ).deleteSync();
      write(
        'android/app/src/main/kotlin/com/example/other/MainActivity.kt',
        'package com.example.other\n',
      );

      expect(checkApplicationId(root, _identity.applicationId), [
        contains('com/example/acmepark/MainActivity.kt is missing'),
        contains('is not in the folder for com.example.acmepark'),
        contains('package is com.example.other'),
      ]);
    });

    test('must match every iOS bundle ID, with RunnerTests for the tests', () {
      edit(
        'ios/Runner.xcodeproj/project.pbxproj',
        (text) => text.replaceFirst(
          'com.example.acmepark.RunnerTests',
          'com.example.acmepark',
        ),
      );

      expect(checkApplicationId(root, _identity.applicationId), [
        contains('expected com.example.acmepark.RunnerTests'),
      ]);
    });
  });

  test('a generated file out of step is reported', () {
    write(iosFile, 'APP_DISPLAY_NAME=Other\n');

    expect(checkGeneratedFiles(root, _identity), [
      '$iosFile is out of step with app_identity.json.',
    ]);
  });
}
