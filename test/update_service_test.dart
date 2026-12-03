import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/update/fieldone_update_service.dart';

void main() {
  const apk = 'https://github.com/ninkuk92/FieldOne-Releases/releases/download/build-145/FieldOne_BUILD145_FINAL.apk';
  final manifest = <String, dynamic>{
    'enabled': true, 'channel': 'stable', 'versionCode': 145,
    'versionName': '0.9.6+145', 'apkUrl': apk, 'notes': '업데이트 테스트',
    'sha256': List.filled(64, 'a').join(), 'sizeBytes': 1024,
  };
  test('disabled release is ignored', () {
    expect(FieldOneRelease.fromJson({'enabled': false}), isNull);
  });
  test('only newer version is offered', () {
    final r = FieldOneRelease.fromJson(manifest)!;
    expect(r.isNewerThan(144), isTrue);
    expect(r.isNewerThan(145), isFalse);
    expect(r.isNewerThan(146), isFalse);
  });
  test('unapproved host, path, query and credentials rejected', () {
    for (final url in [apk.replaceFirst('https', 'http'),
      apk.replaceFirst('github.com', 'github.com.evil.test'),
      apk.replaceFirst('github.com', 'evil@github.com'),
      apk.replaceFirst('FieldOne-Releases', 'FieldOne'),
      apk.replaceFirst('_FINAL.apk', '_TEST.apk'), '$apk?token=secret']) {
      expect(FieldOneUpdateService.isApprovedApkUri(Uri.parse(url)), isFalse, reason: url);
    }
    expect(FieldOneUpdateService.isApprovedApkUri(Uri.parse(apk)), isTrue);
  });
  test('release CDN redirect allowlist', () {
    expect(FieldOneUpdateService.isApprovedRedirect(Uri.parse('https://release-assets.githubusercontent.com/a?sig=abc')), isTrue);
    expect(FieldOneUpdateService.isApprovedRedirect(Uri.parse('https://objects.githubusercontent.com/a')), isTrue);
    expect(FieldOneUpdateService.isApprovedRedirect(Uri.parse('https://evil.test/a')), isFalse);
    expect(FieldOneUpdateService.isApprovedRedirect(Uri.parse('http://release-assets.githubusercontent.com/a')), isFalse);
  });
  test('malformed metadata or wrong channel fails closed', () {
    for (final override in <Map<String, dynamic>>[
      {'versionCode': '145'}, {'versionCode': 146}, {'channel': 'test'},
      {'sha256': 'bad'}, {'sizeBytes': 0}, {'sizeBytes': 300 * 1024 * 1024},
      {'apkUrl': apk.replaceFirst('build-145', 'build-146')},
    ]) {
      expect(() => FieldOneRelease.fromJson({...manifest, ...override}), throwsFormatException);
    }
  });
}
