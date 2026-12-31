// Browser-local IndexedDB. Never sends survey files to a server.
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

class WebBlobStore {
  static Future<dynamic>? _database;
  static Future<dynamic> _open() => _database ??= () async {
    final factory = html.window.indexedDB;
    if (factory == null) throw StateError('브라우저 저장소를 사용할 수 없습니다.');
    try {
      return await factory.open(
        'fieldone-local-v1',
        version: 1,
        onUpgradeNeeded: (event) {
          final dynamic request = event.target;
          request.result.createObjectStore('files');
        },
      );
    } catch (_) {
      _database = null;
      rethrow;
    }
  }();

  static Future<void> put(String key, Uint8List bytes) async {
    final db = await _open();
    final tx = db.transaction('files', 'readwrite');
    final completed = tx.completed;
    await tx.objectStore('files').put(bytes, key);
    await completed;
  }

  static Future<Uint8List> read(String key) async {
    final db = await _open();
    final tx = db.transaction('files', 'readonly');
    final completed = tx.completed;
    final value = await tx.objectStore('files').getObject(key);
    await completed;
    if (value is Uint8List) return value;
    if (value is ByteBuffer) return value.asUint8List();
    if (value is List) return Uint8List.fromList(value.cast<int>());
    throw StateError('저장된 파일을 찾지 못했습니다. 브라우저 저장소를 확인하세요.');
  }

  static Future<void> delete(String key) async {
    final db = await _open();
    final tx = db.transaction('files', 'readwrite');
    final completed = tx.completed;
    await tx.objectStore('files').delete(key);
    await completed;
  }

  static void download(Uint8List bytes, String name, String mime) {
    final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes], mime));
    final link = html.AnchorElement(href: url)..download = name;
    html.document.body?.append(link);
    link.click();
    link.remove();
    // Safari may still be reading the blob after the click.
    Future<void>.delayed(
      const Duration(minutes: 2),
      () => html.Url.revokeObjectUrl(url),
    );
  }
}
