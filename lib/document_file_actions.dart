import 'dart:io';

import 'package:flutter/material.dart';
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

enum _DocumentChoice { open, share, save }

/// All disciplines offer the same actions after generating an Excel file.
Future<void> showGeneratedExcelActions(
  BuildContext context, {
  required String path,
  required String title,
  required Future<bool> Function() saveCopy,
}) async {
  final choice = await showDialog<_DocumentChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('$title 생성 완료'),
      content: const Text('생성한 파일을 열거나 이메일·공유하거나 다른 위치에 저장합니다.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('닫기'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _DocumentChoice.save),
          child: const Text('다른 위치에 저장'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _DocumentChoice.share),
          child: const Text('이메일·공유'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, _DocumentChoice.open),
          child: const Text('열기'),
        ),
      ],
    ),
  );
  if (!context.mounted || choice == null) return;
  String? message;
  switch (choice) {
    case _DocumentChoice.open:
      message = await DocumentFileActions.open(
        path,
        DocumentFileActions.excelMime,
      );
    case _DocumentChoice.share:
      message = await DocumentFileActions.share(path, title);
    case _DocumentChoice.save:
      message = await saveCopy() ? 'Excel 파일을 저장했습니다.' : '저장이 취소되었습니다.';
  }
  if (context.mounted && message != null) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
