import 'package:flutter_test/flutter_test.dart';
import 'package:nextlink/core/utils/app_update_checker.dart';
import 'package:pub_semver/pub_semver.dart';

Map<String, Object> release(
  String version,
  String asset, {
  bool beta = false,
}) => {
  'tag_name': 'v$version',
  'prerelease': beta,
  'assets': [
    {'name': asset},
  ],
};

void main() {
  const shadow = 'NextLink-arm64-v8a-s.apk';
  const original = 'NextLink-arm64-v8a.apk';

  test('beta 4 can upgrade to the stable 1.1.0 build 5', () {
    final installed = AppBuild(Version.parse('1.0.0-beta'), 4, 'original', [
      'arm64-v8a',
    ]);
    final update = AppUpdateChecker.selectUpdate([
      release('1.1.0+5', shadow),
      release('1.1.0+5', original),
    ], installed);
    expect(update?.version.toString(), '1.1.0+5');
    expect(update?.downloadUrl.pathSegments.last, original);
  });

  test(
    'finds compatible beta by version and build, matching ABI and flavor',
    () {
      final installed = AppBuild(Version.parse('1.0.0-beta'), 4, 'shadow', [
        'arm64-v8a',
      ]);
      final update = AppUpdateChecker.selectUpdate([
        release('1.0.0-beta+4', shadow, beta: true),
        release('1.1.0-beta+9', original, beta: true),
        release('1.1.0-beta+8', 'NextLink-x86_64-s.apk', beta: true),
        release('1.0.0-beta+5', shadow, beta: true),
        release('1.0.0-beta+6', shadow, beta: true),
      ], installed);
      expect(update?.version.toString(), '1.0.0-beta+6');
      expect(update?.downloadUrl.host, 'github.com');
      expect(update?.downloadUrl.pathSegments.last, shadow);
    },
  );

  test('installed stable builds stay on the stable update channel', () {
    final installed = AppBuild(Version.parse('1.2.0'), 8, 'original', [
      'arm64-v8a',
    ]);
    expect(
      AppUpdateChecker.selectUpdate([
        release('1.3.0-beta+10', original, beta: true),
        release('1.3.0+8', original),
        release('1.0.0+12', original),
      ], installed),
      isNull,
    );
    expect(
      AppUpdateChecker.selectUpdate([
        release('1.3.0+9', original),
      ], installed)?.version.toString(),
      '1.3.0+9',
    );
  });
}
