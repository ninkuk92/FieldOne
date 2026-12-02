import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class PhotoStorage {
  PhotoStorage._();

  static final ImagePicker picker = ImagePicker();

  static Future<String?> pickAndSave({
    required ImageSource source,
    required String siteId,
    required int slot,
  }) async {
    final picked = await picker.pickImage(
      source: source,
      preferredCameraDevice: CameraDevice.rear,
      imageQuality: 95,
      maxWidth: 2400,
      maxHeight: 2400,
    );
    if (picked == null) return null;
    return saveXFile(picked, siteId: siteId, slot: slot);
  }

  static Future<String> saveXFile(
    XFile picked, {
    required String siteId,
    required int slot,
  }) async {
    return saveBytes(
      await picked.readAsBytes(),
      siteId: siteId,
      slot: slot,
    );
  }

  static Uint8List normalizeBytes(
    Uint8List sourceBytes, {
    required int slot,
  }) {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw const FormatException('선택한 사진 형식을 읽을 수 없습니다.');
    }

    final oriented = img.bakeOrientation(decoded);
    // All HWPX photo frames use one identical output size.
    // The slot parameter is retained for file naming/backward compatibility.
    const targetWidth = 1472;
    const targetHeight = 1056;
    final targetRatio = targetWidth / targetHeight;
    final sourceRatio = oriented.width / oriented.height;

    late final img.Image cropped;
    if (sourceRatio > targetRatio) {
      final cropWidth = (oriented.height * targetRatio).round();
      final x = ((oriented.width - cropWidth) / 2).round();
      cropped = img.copyCrop(
        oriented,
        x: x,
        y: 0,
        width: cropWidth,
        height: oriented.height,
      );
    } else {
      final cropHeight = (oriented.width / targetRatio).round();
      final y = ((oriented.height - cropHeight) / 2).round();
      cropped = img.copyCrop(
        oriented,
        x: 0,
        y: y,
        width: oriented.width,
        height: cropHeight,
      );
    }

    final resized = img.copyResize(
      cropped,
      width: targetWidth,
      height: targetHeight,
      interpolation: img.Interpolation.average,
    );
    return Uint8List.fromList(img.encodeJpg(resized, quality: 88));
  }

  static Future<Uint8List> readNormalized(
    String path, {
    required int slot,
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const FormatException('사진 파일을 찾을 수 없습니다.');
    }
    return normalizeBytes(await file.readAsBytes(), slot: slot);
  }

  static Future<String> saveBytes(
    Uint8List sourceBytes, {
    required String siteId,
    required int slot,
  }) async {
    final jpegBytes = normalizeBytes(sourceBytes, slot: slot);

    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(
      p.join(documents.path, 'field_report_photos'),
    );
    await directory.create(recursive: true);

    final safeSiteId = siteId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File(
      p.join(
        directory.path,
        '${safeSiteId}_photo${slot}_${DateTime.now().microsecondsSinceEpoch}.jpg',
      ),
    );
    await file.writeAsBytes(jpegBytes, flush: true);
    return file.path;
  }

  static bool exists(String path) => path.isNotEmpty && File(path).existsSync();

  /// Pure path guard (also exercised by the regression test).
  static bool isSafeManagedPhotoPath(String path, String documentsPath) {
    if (path.isEmpty) return false;
    final managedRoot = p.normalize(p.absolute(
        p.join(documentsPath, 'field_report_photos')));
    final candidate = p.normalize(p.absolute(path));
    return p.isWithin(managedRoot, candidate) &&
        candidate.toLowerCase().endsWith('.jpg');
  }

  static Future<void> deleteManaged(String path) async {
    if (path.isEmpty) return;
    // Never delete an arbitrary path stored in old or malformed survey data.
    // Only generated files inside this app's managed photo folder may be removed.
    final documents = await getApplicationDocumentsDirectory();
    if (!isSafeManagedPhotoPath(path, documents.path)) return;
    final candidate = p.normalize(p.absolute(path));
    final file = File(candidate);
    if (!await file.exists()) return;
    try {
      await file.delete();
    } on FileSystemException {
      // A missing/locked old image must not prevent the user from replacing it.
    }
  }
}
