import 'package:flutter_test/flutter_test.dart';
import 'package:tada/update/app_version.dart';

AppVersion v(String text) => AppVersion.tryParse(text)!;

void main() {
  group('parse', () {
    test('reads pubspec versions, tags and short forms', () {
      expect(v('0.1.2+3'), const AppVersion(0, 1, 2, build: 3));
      expect(v('0.1.2'), const AppVersion(0, 1, 2));
      expect(v('v0.1.2'), const AppVersion(0, 1, 2));
      expect(v(' v1.4 '), const AppVersion(1, 4, 0));
      expect(v('2'), const AppVersion(2, 0, 0));
      expect(v('10.20.30+400').build, 400);
    });

    test('rejects what is not a version', () {
      for (final text in [
        '',
        'v',
        'latest',
        '0.1.2-beta',
        '0.1.2+',
        '1..2',
        'tada-0.1.2',
      ]) {
        expect(AppVersion.tryParse(text), isNull, reason: text);
      }
    });

    test('prints like pubspec', () {
      expect(v('0.1.2+3').toString(), '0.1.2+3');
      expect(v('v0.1.2').toString(), '0.1.2');
      expect(v('0.1.2+3').name, '0.1.2');
    });
  });

  group('isNewerThan', () {
    final installed = v('0.1.2+3');

    test('a newer name with a higher build is newer', () {
      expect(v('0.1.3+4').isNewerThan(installed), isTrue);
      expect(v('0.2.0+4').isNewerThan(installed), isTrue);
      expect(v('1.0.0+10').isNewerThan(installed), isTrue);
    });

    test('compares numbers, not text', () {
      expect(v('0.1.10+11').isNewerThan(v('0.1.9+10')), isTrue);
      expect(v('0.1.9+10').isNewerThan(v('0.1.10+11')), isFalse);
    });

    test('the same version is not newer', () {
      expect(v('0.1.2+3').isNewerThan(installed), isFalse);
    });

    test('the same name with a higher build is newer (a rebuild)', () {
      expect(v('0.1.2+4').isNewerThan(installed), isTrue);
    });

    test('older names are never newer, whatever the build', () {
      expect(v('0.1.1+2').isNewerThan(installed), isFalse);
      expect(v('0.1.1+9').isNewerThan(installed), isFalse);
      expect(v('0.0.9').isNewerThan(installed), isFalse);
    });

    test(
      'a newer name whose build is not higher is refused, as Android would',
      () {
        expect(v('0.1.3+3').isNewerThan(installed), isFalse);
        expect(v('0.1.3+2').isNewerThan(installed), isFalse);
      },
    );

    test('without a build number on either side the name decides', () {
      expect(v('v0.1.3').isNewerThan(installed), isTrue);
      expect(v('v0.1.2').isNewerThan(installed), isFalse);
      expect(v('0.1.3+4').isNewerThan(v('0.1.2')), isTrue);
    });
  });
}
