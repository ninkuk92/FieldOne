import 'package:share_plus/share_plus.dart';
import 'document_archive.dart';
import 'web_blob_store.dart';

class DocumentFileActions {
  static const excelMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const hwpxMime = 'application/hwp+zip';
  static String _name(String path) => path.split('/').last;
  static Future<bool> save(String path, String mime) async {
    final bytes = await DocumentArchive.read(path);
    WebBlobStore.download(bytes, _name(path), mime);
    return true; // browser download requested, not confirmation of an OS save
  }

  static Future<String?> open(String path, String mime) async {
    try {
      await save(path, mime);
      return '파일 다운로드를 요청했습니다. Safari의 파일 앱에서 열어 주세요.';
    } catch (e) {
      return '파일을 열지 못했습니다: $e';
    }
  }

  static Future<String?> share(String path, String title) async {
    final mime = path.toLowerCase().endsWith('.hwpx') ? hwpxMime : excelMime;
    try {
      final bytes = await DocumentArchive.read(path);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, name: _name(path), mimeType: mime)],
          fileNameOverrides: [_name(path)],
          subject: title,
        ),
      );
      return null;
    } catch (_) {
      try {
        await save(path, mime);
        return '공유가 지원되지 않아 다운로드를 요청했습니다. 파일 앱에서 공유하세요.';
      } catch (e) {
        return '파일 공유 실패: $e';
      }
    }
  }
}
