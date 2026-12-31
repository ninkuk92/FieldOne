import 'dart:typed_data';
import 'web_blob_store.dart';

class DocumentBackend {
  static Future<String> write(String id, String name, Uint8List bytes) async {
    final key = 'webdoc:$id/$name';
    await WebBlobStore.put(key, bytes);
    return key;
  }

  static Future<Uint8List> read(String path) => WebBlobStore.read(path);
  // The index may outlive browser storage eviction; read reports that clearly.
  static Future<bool> exists(String path) async {
    try {
      await WebBlobStore.read(path);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<String>> legacyFiles() async => [];
  static Future<void> deleteNew(String path) => WebBlobStore.delete(path);
}
