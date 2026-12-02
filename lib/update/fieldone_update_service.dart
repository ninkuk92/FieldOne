import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Official update feed and APK downloads are restricted to FieldOne's HTTPS host.
/// The actual release APK must use the installed application's original signing key.
class FieldOneRelease {
  const FieldOneRelease({
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    required this.notes,
    this.requiredUpdate = false,
  });

  final int versionCode;
  final String versionName;
  final Uri apkUrl;
  final String notes;
  final bool requiredUpdate;

  bool isNewerThan(int installedCode) => versionCode > installedCode;

  static FieldOneRelease? fromJson(Map<String, dynamic> json) {
    if (json['enabled'] != true) return null;
    final code = json['versionCode'];
    final name = json['versionName'];
    final url = json['apkUrl'];
    final notes = json['notes'];
    if (code is! int || code < 1 || name is! String || name.isEmpty ||
        url is! String || notes is! String) {
      throw const FormatException('업데이트 서버의 버전 정보가 올바르지 않습니다.');
    }
    final apkUri = Uri.tryParse(url);
    if (apkUri == null ||
        !FieldOneUpdateService.isApprovedApkUri(apkUri)) {
      throw const FormatException('승인되지 않은 APK 다운로드 주소입니다.');
    }
    return FieldOneRelease(
      versionCode: code,
      versionName: name,
      apkUrl: apkUri,
      notes: notes,
      requiredUpdate: json['required'] == true,
    );
  }
}

class FieldOneUpdateService {
  FieldOneUpdateService._();

  static const String officialHost = 'fieldon-survey.vercel.app';
  static const String updatePage =
      'https://fieldon-survey.vercel.app/fieldone-updates/';
  static const String manifestUrl =
      'https://fieldon-survey.vercel.app/fieldone-updates/latest.json';
  static const MethodChannel _channel = MethodChannel('field_report/file_opener');

  static bool isApprovedApkUri(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host == officialHost &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      uri.path.startsWith('/fieldone-updates/') &&
      uri.path.toLowerCase().endsWith('.apk') &&
      uri.fragment.isEmpty && uri.query.isEmpty;

  static Future<int> installedBuild() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('앱 버전 확인은 Android에서 지원합니다.');
    }
    final info = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
    final code = info?['versionCode'];
    if (code is int && code > 0) return code;
    throw const FormatException('현재 앱의 빌드번호를 확인할 수 없습니다.');
  }

  static Future<FieldOneRelease?> checkForUpdate() async {
    final installed = await installedBuild();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
    try {
      final request = await client.getUrl(Uri.parse(manifestUrl)).timeout(
            const Duration(seconds: 8),
          );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      // Never follow a cross-host redirect for release metadata.
      request.followRedirects = false;
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('업데이트 정보 요청 실패 (${response.statusCode})');
      }
      var count = 0;
      final chunks = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 8))) {
        count += chunk.length;
        if (count > 64 * 1024) {
          throw const FormatException('업데이트 정보의 크기가 너무 큽니다.');
        }
        chunks.addAll(chunk);
      }
      final body = jsonDecode(utf8.decode(chunks));
      if (body is! Map<String, dynamic>) {
        throw const FormatException('업데이트 정보는 JSON 객체여야 합니다.');
      }
      final release = FieldOneRelease.fromJson(body);
      if (release == null || !release.isNewerThan(installed)) return null;
      return release;
    } finally {
      client.close(force: true);
    }
  }

  /// Android's browser/installer handle APK downloads. No silent installation,
  /// unknown-sources bypass, or app-data deletion is attempted.
  static Future<void> openApkDownload(FieldOneRelease release) =>
      _openOfficialUrl(release.apkUrl.toString());

  static Future<void> openUpdatePage() => _openOfficialUrl(updatePage);

  static Future<void> _openOfficialUrl(String address) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('다운로드 페이지 열기는 Android에서 지원합니다.');
    }
    final uri = Uri.parse(address);
    if (uri.scheme != 'https' || uri.host != officialHost ||
        uri.userInfo.isNotEmpty || uri.port != 443 ||
        !uri.path.startsWith('/fieldone-updates/')) {
      throw const FormatException('승인되지 않은 업데이트 주소입니다.');
    }
    await _channel.invokeMethod<void>('openWebsite', <String, String>{
      'url': address,
    });
  }
}
