import 'dart:io';

import 'package:field_report_mvp/kakao_map_service.dart';
import 'package:field_report_mvp/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('manual map is kept without geocoded coordinates and survives JSON', () async {
    final directory = await Directory.systemTemp.createTemp('fieldone_manual_map_');
    try {
      final file = File('${directory.path}/map.jpg');
      await file.writeAsBytes(const <int>[0xff, 0xd8, 0xff, 0xd9]);
      final site = SiteRecord(
          id: 'map-test', address: '시험 주소', photo1Path: file.path,
          mapRendererVersion: 2);
      expect(site.hasCurrentSatelliteMap, isTrue);
      final restored = SiteRecord.fromJson(site.toJson());
      expect(restored.hasCurrentSatelliteMap, isTrue);
      expect(restored.registeredPhotoCount, 1);
      expect(restored.mapLatitude, isNull);
      expect(restored.mapLongitude, isNull);
      final oldRecord = SiteRecord(id: 'stale', photo1Path: file.path,
          mapRendererVersion: 0);
      expect(oldRecord.hasCurrentSatelliteMap, isFalse);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('Kakao JS key validation and map SDK without Cloud Run', () {
    const key = '0123456789abcdef0123456789abcdef';
    expect(KakaoMapService.isValidJsKey(key), isTrue);
    expect(KakaoMapService.isValidJsKey('short'), isFalse);
    final html = KakaoMapService.mapHtml(
      javascriptKey: key,
      address: '전남 무안군',
      zoomLevel: 4,
      mapStyle: 'SKYVIEW',
    );
    expect(html, contains('dapi.kakao.com/v2/maps/sdk.js'));
    expect(html, contains('addressSearch('));
    expect(html, contains('MapTypeId.SKYVIEW'));
    expect(html, isNot(contains('field-report-map-server')));
    expect(KakaoMapService.registeredOrigin, 'https://fieldon-survey.vercel.app/');
  });
}
