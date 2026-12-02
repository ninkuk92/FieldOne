import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/update/fieldone_update_service.dart';

void main() {
  const apk = 'https://fieldon-survey.vercel.app/fieldone-updates/FieldOne_131.apk';
  test('disabled release is ignored', () {
    expect(FieldOneRelease.fromJson({'enabled': false}), isNull);
  });
  test('newer version is offered, same version is not', () {
    final r = FieldOneRelease.fromJson({
      'enabled': true,
      'versionCode': 131,
      'versionName': '0.9.6+131',
      'apkUrl': apk,
      'notes': '업데이트 테스트',
    })!;
    expect(r.isNewerThan(130), isTrue);
    expect(r.isNewerThan(131), isFalse);
    expect(r.isNewerThan(132), isFalse);
  });
  test('unapproved hosts and paths are rejected', () {
    final invalid = [
      'http://fieldon-survey.vercel.app/fieldone-updates/a.apk',
      'https://evil.example.com/fieldone-updates/a.apk',
      'https://fieldon-survey.vercel.app.evil.example/a.apk',
      'https://fieldon-survey.vercel.app/other/a.apk',
      'https://fieldon-survey.vercel.app/fieldone-updates/not-an-apk',
      'https://evil@fieldon-survey.vercel.app/fieldone-updates/a.apk',
    ];
    for (final url in invalid) {
      expect(FieldOneUpdateService.isApprovedApkUri(Uri.parse(url)), isFalse,
          reason: url);
    }
    expect(FieldOneUpdateService.isApprovedApkUri(Uri.parse(apk)), isTrue);
  });
  test('invalid version codes do not trigger updates', () {
    expect(() => FieldOneRelease.fromJson({
      'enabled': true,
      'versionCode': '131',
      'versionName': '0.9.6+131',
      'apkUrl': apk,
      'notes': '',
    }), throwsFormatException);
  });
}
