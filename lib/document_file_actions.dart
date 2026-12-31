import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'document_platform_actions.dart';
import 'document_web_dialog.dart';
export 'document_platform_actions.dart';
enum _DocumentChoice { open, share, save }

/// All disciplines offer the same actions after generating an Excel file.
Future<void> showGeneratedExcelActions(
  BuildContext context, {
  required String path,
  required String title,
  required Future<bool> Function() saveCopy,
}) async {
  if (kIsWeb) {
    await showWebDocumentActions(context, path, DocumentFileActions.excelMime);
    return;
  }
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
