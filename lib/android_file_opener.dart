import 'dart:io';

import 'package:flutter/services.dart';

class AndroidFileOpener {
  static const MethodChannel _channel = MethodChannel(
    'field_report/file_opener',
  );

  static Future<String?> shareAttachments({
    required List<String> paths,
    required String subject,
    required String text,
    required String title,
  }) async {
    if (!Platform.isAndroid) return 'Android가 아닙니다.';
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'shareAttachments', <String, dynamic>{
          'paths': paths, 'subject': subject, 'text': text, 'title': title,
        });
      return result?['status'] == 'launched' ? null
          : (result?['message'] ?? '이메일 선택창을 열 수 없습니다.');
    } on PlatformException catch (e) {
      return e.message ?? 'Android 이메일 연결 오류';
    }
  }

  static Future<String?> openWithChooser({
    required String path,
    required String mimeType,
    required String title,
  }) async {
    if (!Platform.isAndroid) return 'Android 앱 선택창을 사용할 수 없는 환경입니다.';
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'openWithChooser',
        <String, dynamic>{
          'path': path,
          'mimeType': mimeType,
          'title': title,
        },
      );
      if (result?['status'] == 'launched') return null;
      return result?['message'] as String? ?? '파일을 열 앱을 찾지 못했습니다.';
    } on PlatformException catch (error) {
      return error.message ?? 'Android 앱 선택창을 열지 못했습니다.';
    }
  }
}
