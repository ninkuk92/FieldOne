import 'dart:typed_data';
import 'dart:math';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'web_blob_store.dart';

class PhotoStorage {
  static final ImagePicker picker = ImagePicker();
  static Future<String?> pickAndSave({
    required ImageSource source,
    required String siteId,
    required int slot,
  }) async {
    final picked = await picker.pickImage(source: source, imageQuality: 95);
    return picked == null
        ? null
        : saveXFile(picked, siteId: siteId, slot: slot);
  }

  static Uint8List normalizeBytes(Uint8List sourceBytes, {required int slot}) {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) throw const FormatException('사진 형식을 읽을 수 없습니다.');
    final oriented = img.bakeOrientation(decoded);
    const w = 1472, h = 1056;
    final ratio = w / h, sourceRatio = oriented.width / oriented.height;
    final cw = sourceRatio > ratio
        ? (oriented.height * ratio).round()
        : oriented.width;
    final ch = sourceRatio > ratio
        ? oriented.height
        : (oriented.width / ratio).round();
    final crop = img.copyCrop(
      oriented,
      x: ((oriented.width - cw) / 2).round(),
      y: ((oriented.height - ch) / 2).round(),
      width: cw,
      height: ch,
    );
    return Uint8List.fromList(
      img.encodeJpg(
        img.copyResize(
          crop,
          width: w,
          height: h,
          interpolation: img.Interpolation.average,
        ),
        quality: 88,
      ),
    );
  }

  static Future<String> saveXFile(
    XFile picked, {
    required String siteId,
    required int slot,
  }) async => saveBytes(await picked.readAsBytes(), siteId: siteId, slot: slot);
  static Future<String> saveBytes(
    Uint8List bytes, {
    required String siteId,
    required int slot,
  }) async {
    final key =
        'webphoto:${DateTime.now().microsecondsSinceEpoch}:${Random.secure().nextInt(1000000000)}';
    await WebBlobStore.put(key, normalizeBytes(bytes, slot: slot));
    return key;
  }

  static Future<Uint8List> readNormalized(String path, {required int slot}) =>
      WebBlobStore.read(path);
  static bool exists(String path) => path.startsWith('webphoto:');
  static bool isSafeManagedPhotoPath(String path, String documentsPath) =>
      exists(path);
  static Future<void> deleteManaged(String path) async {
    if (exists(path)) await WebBlobStore.delete(path);
  }
}
