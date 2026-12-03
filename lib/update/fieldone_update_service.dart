import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class FieldOneRelease {
  const FieldOneRelease({required this.versionCode, required this.versionName,
    required this.apkUrl, required this.notes, required this.sha256Hex,
    required this.sizeBytes});
  final int versionCode;
  final String versionName;
  final Uri apkUrl;
  final String notes;
  final String sha256Hex;
  final int sizeBytes;
  bool isNewerThan(int installedCode) => versionCode > installedCode;

  static FieldOneRelease? fromJson(Map<String, dynamic> json) {
    if (json['enabled'] != true) return null;
    final code = json['versionCode'];
    final name = json['versionName'];
    final url = json['apkUrl'];
    final notes = json['notes'];
    final hash = json['sha256'];
    final size = json['sizeBytes'];
    if (code is! int || code < 1 || name is! String || name.isEmpty ||
        url is! String || notes is! String || hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) || size is! int ||
        size <= 0 || size > FieldOneUpdateService.maxApkBytes ||
        json['channel'] != 'stable' ||
        !RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$').hasMatch(name) ||
        !name.endsWith('+$code')) {
      throw const FormatException('정식 업데이트 정보가 올바르지 않습니다.');
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !FieldOneUpdateService.isApprovedApkUri(uri) ||
        uri.path != '/${FieldOneUpdateService.releaseRepo}/releases/download/build-$code/FieldOne_BUILD${code}_FINAL.apk') {
      throw const FormatException('승인되지 않은 APK 다운로드 주소입니다.');
    }
    return FieldOneRelease(versionCode: code, versionName: name, apkUrl: uri,
      notes: notes, sha256Hex: hash, sizeBytes: size);
  }
}

class FieldOneUpdateService {
  FieldOneUpdateService._();
  // Public distribution only. Never embed a GitHub credential in the app.
  static const releaseRepo = 'ninkuk92/FieldOne-Releases';
  static const manifestUrl = 'https://api.github.com/repos/$releaseRepo/releases/latest';
  static const maxApkBytes = 250 * 1024 * 1024;
  static const _channel = MethodChannel('field_report/file_opener');
  static bool _https(Uri uri) => uri.scheme == 'https' && uri.port == 443 &&
      uri.userInfo.isEmpty && uri.fragment.isEmpty;
  static bool isApprovedApkUri(Uri uri) => _https(uri) &&
      uri.host == 'github.com' && !uri.hasQuery &&
      RegExp(r'^/ninkuk92/FieldOne-Releases/releases/download/build-[0-9]+/FieldOne_BUILD[0-9]+_FINAL\.apk$').hasMatch(uri.path);
  static bool isApprovedRedirect(Uri uri) => _https(uri) &&
      (uri.host == 'release-assets.githubusercontent.com' ||
       uri.host == 'objects.githubusercontent.com');

  static Future<Map<String, dynamic>> appInfo() async {
    if (!Platform.isAndroid) throw UnsupportedError('Android 전용 업데이트');
    final info = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
    if (info == null || info['versionCode'] is! int) {
      throw const FormatException('설치 버전 확인 실패');
    }
    return info;
  }
  static Future<FieldOneRelease?> checkForUpdate() async {
    final info = await appInfo();
    if (info['packageName'] != 'com.example.field_report_mvp') return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(manifestUrl));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'FieldOne-Updater');
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('배포 서버 응답 ${res.statusCode}');
      final bytes = <int>[];
      await for (final part in res.timeout(const Duration(seconds: 15))) {
        bytes.addAll(part);
        if (bytes.length > 256 * 1024) throw const FormatException('배포 정보 용량 초과');
      }
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (json['draft'] != false || json['prerelease'] != false) return null;
      final manifest = jsonDecode(json['body'] as String) as Map<String, dynamic>;
      final release = FieldOneRelease.fromJson(manifest);
      if (release == null) return null;
      if (json['tag_name'] != 'build-${release.versionCode}') {
        throw const FormatException('배포 태그 불일치');
      }
      if (!(json['assets'] as List).any((a) => a is Map &&
          a['browser_download_url'] == release.apkUrl.toString() &&
          a['size'] == release.sizeBytes && a['state'] == 'uploaded' &&
          (a['digest'] == null || a['digest'] == 'sha256:${release.sha256Hex}'))) {
        throw const FormatException('배포 APK 정보 불일치');
      }
      return release.isNewerThan(info['versionCode'] as int) ? release : null;
    } finally { client.close(force: true); }
  }

  static Future<File> download(FieldOneRelease release,
      void Function(int received, int total, int attempt) progress) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/fieldone_updates');
    await dir.create(recursive: true);
    final dest = File('${dir.path}/FieldOne_BUILD${release.versionCode}_FINAL.apk');
    final partial = File('${dest.path}.part');
    for (var attempt = 1; attempt <= 3; attempt++) {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
      IOSink? sink;
      try {
        progress(0, release.sizeBytes, attempt);
        if (await dest.exists()) {
          if (await dest.length() == release.sizeBytes &&
              (await sha256.bind(dest.openRead()).first).toString() == release.sha256Hex) {
            progress(release.sizeBytes, release.sizeBytes, attempt);
            return dest;
          }
          await dest.delete();
        }
        if (await partial.exists()) await partial.delete();
        var uri = release.apkUrl;
        if (!isApprovedApkUri(uri)) throw const FormatException('APK URL 오류');
        HttpClientResponse? response;
        for (var hop = 0; hop < 5; hop++) {
          final request = await client.getUrl(uri);
          request.followRedirects = false;
          response = await request.close().timeout(const Duration(seconds: 30));
          if (response.statusCode == 200) break;
          if (![301, 302, 303, 307, 308].contains(response.statusCode)) {
            throw HttpException('APK 다운로드 실패 ${response.statusCode}');
          }
          final location = response.headers.value(HttpHeaders.locationHeader);
          if (location == null) throw const FormatException('다운로드 주소 없음');
          final next = uri.resolve(location);
          if (!isApprovedRedirect(next)) throw const FormatException('미승인 다운로드 서버');
          await response.drain<void>().timeout(const Duration(seconds: 15));
          uri = next;
        }
        if (response == null || response.statusCode != 200) throw const FormatException('다운로드 연결 실패');
        if (response.contentLength >= 0 && response.contentLength != release.sizeBytes) {
          throw const FormatException('APK 크기 불일치');
        }
        final output = partial.openWrite();
        sink = output;
        var count = 0;
        // Stream to disk; no full APK is kept in memory.
        final chunks = response.timeout(const Duration(seconds: 30)).map((part) {
          count += part.length;
          if (count > release.sizeBytes) throw const FormatException('APK 크기 초과');
          progress(count, release.sizeBytes, attempt);
          return part;
        });
        await output.addStream(chunks);
        await output.flush();
        await output.close();
        sink = null;
        if (count != release.sizeBytes ||
            (await sha256.bind(partial.openRead()).first).toString() != release.sha256Hex) {
          throw const FormatException('APK 무결성 검사 실패');
        }
        return await partial.rename(dest.path);
      } catch (_) {
        if (sink != null) { try { await sink.close(); } catch (_) {} }
        if (await partial.exists()) await partial.delete();
        if (attempt == 3) rethrow;
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      } finally { client.close(force: true); }
    }
    throw StateError('다운로드 실패');
  }

  static Future<String> backup(String preferencesJson) async {
    final path = await _channel.invokeMethod<String>('backupBeforeUpdate', {'preferencesJson': preferencesJson});
    if (path == null || path.isEmpty) throw StateError('백업 실패');
    return path;
  }
  static Future<String?> latestBackup() => _channel.invokeMethod<String>('latestUpdateBackup');
  static Future<String> install(File apk, FieldOneRelease release) async {
    return await _channel.invokeMethod<String>('installUpdate', {
      'path': apk.path, 'versionCode': release.versionCode,
    }) ?? 'unknown';
  }
}
