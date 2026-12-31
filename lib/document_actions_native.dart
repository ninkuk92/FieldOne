import 'dart:io';

import 'package:file_saver/file_saver.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'android_file_opener.dart';

class DocumentFileActions {
  static const excelMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const hwpxMime = 'application/hwp+zip';

  /// Copy the generated document only after the user chooses a destination.
  /// A cancelled system picker is not reported as a successful save.
  static Future<bool> save(String path, String mime) async {
    final extension = p.extension(path).replaceFirst('.', '').toLowerCase();
    final saved = await FileSaver.instance.saveAs(
      name: p.basenameWithoutExtension(path),
      bytes: await File(path).readAsBytes(),
      fileExtension: extension,
      includeExtension: true,
      mimeType: mime == excelMime ? MimeType.microsoftExcel : MimeType.other,
      customMimeType: mime == excelMime ? null : mime,
    );
    return saved != null && saved.isNotEmpty;
  }

  static Future<String?> open(String path, String mime) async {
    try {
      if (Platform.isAndroid) {
        try {
          final error = await AndroidFileOpener.openWithChooser(
            path: path,
            mimeType: mime,
            title: '파일을 열 앱 선택',
          );
          if (error == null) return null;
        } catch (_) {
          // Try the cross-platform opener if the native chooser is unavailable.
        }
      }
      final result = await OpenFilex.open(path, type: mime);
      return result.type == ResultType.done ? null : result.message;
    } catch (e) {
      return '파일 열기 실패: $e';
    }
  }

  static Future<String?> share(String path, String title) async {
    final subject = '[현장조사] $title';
    final body = '$title 파일을 첨부합니다.';
    try {
      if (Platform.isAndroid) {
        try {
          final error = await AndroidFileOpener.shareAttachments(
            paths: [path],
            subject: subject,
            text: body,
            title: '이메일·공유',
          );
          if (error == null) return null;
        } catch (_) {
          // Fall back to the system share sheet.
        }
      }
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], subject: subject, text: body),
      );
      return null;
    } catch (e) {
      return '이메일·공유 연결 실패: $e';
    }
  }
}
