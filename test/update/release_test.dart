import 'package:flutter_test/flutter_test.dart';
import 'package:tada/update/app_version.dart';
import 'package:tada/update/release.dart';

import 'fakes.dart';

void main() {
  test('reads a release made by tool/release.sh', () {
    final release = Release.fromGitHub(githubRelease())!;
    expect(release.version, const AppVersion(0, 1, 3, build: 4));
    expect(release.apkName, 'tada-0.1.3-build4.apk');
    expect(
      release.apkUrl.toString(),
      'https://github.com/ranjit-parva/tada/releases/download/v0.1.3/tada-0.1.3-build4.apk',
    );
    expect(release.apkSize, 58720256);
    expect(
      release.pageUrl.toString(),
      'https://github.com/ranjit-parva/tada/releases/tag/v0.1.3',
    );
    expect(release.notes, 'Tada now updates itself.\n\n• One tap installs it');
  });

  test('a build number in the tag wins over the file name', () {
    final release = Release.fromGitHub(githubRelease(tag: 'v0.1.3+7'))!;
    expect(release.version, const AppVersion(0, 1, 3, build: 7));
  });

  test('an APK named any other way still works, by name only', () {
    final release = Release.fromGitHub(
      githubRelease(asset: 'tada-0.1.3-1a2b3c4.apk'),
    )!;
    expect(release.version, const AppVersion(0, 1, 3));
  });

  test('picks the APK among other files', () {
    final json = githubRelease();
    (json['assets'] as List).insert(0, {
      'name': 'checksums.txt',
      'state': 'uploaded',
      'size': 90,
      'browser_download_url': 'https://github.com/x/checksums.txt',
    });
    expect(Release.fromGitHub(json)!.apkName, 'tada-0.1.3-build4.apk');
  });

  test(
    'nothing to install: no APK, a draft, a pre-release, an odd tag or junk',
    () {
      expect(Release.fromGitHub(githubRelease(asset: null)), isNull);
      expect(Release.fromGitHub(githubRelease(draft: true)), isNull);
      expect(Release.fromGitHub(githubRelease(prerelease: true)), isNull);
      expect(Release.fromGitHub(githubRelease(tag: 'nightly')), isNull);
      expect(Release.fromGitHub(null), isNull);
      expect(Release.fromGitHub('Not Found'), isNull);
      expect(
        Release.fromGitHub({'message': 'API rate limit exceeded'}),
        isNull,
      );
      final half = githubRelease();
      ((half['assets'] as List).first as Map)['state'] = 'starter';
      expect(Release.fromGitHub(half), isNull);
    },
  );

  test('notes lose their Markdown', () {
    expect(
      cleanNotes(
        '## What\'s new\r\n\r\n* **Faster** quick add\r\n- `#list` works\r\n\r\n\r\n\r\n'
        'Thanks!<!-- hidden -->\n',
      ),
      "What's new\n\n• Faster quick add\n• #list works\n\nThanks!",
    );
    expect(cleanNotes('   '), '');
  });
}
