import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'kakao_map_service.dart';
import 'kakao_satellite_map_page.dart';
import 'photo_storage.dart';
import 'photo_view.dart';

/// Separate location maps for electrical/building surveys. These records use
/// independent keys; mechanical/other SiteRecord images remain untouched.
class SurveyLocationMap {
  const SurveyLocationMap({
    this.address = '',
    this.photoPath = '',
    this.mapStyle = 'HYBRID',
    this.zoomLevel = 4,
    this.longitude,
    this.latitude,
    this.matchedAddress = '',
    this.captureAddress = '',
    this.manual = false,
  });

  final String address;
  final String photoPath;
  final String mapStyle;
  final int zoomLevel;
  final double? longitude;
  final double? latitude;
  final String matchedAddress;
  final String captureAddress;
  final bool manual;

  bool get imageIsCurrent => PhotoStorage.exists(photoPath) &&
      (manual || address.trim() == captureAddress.trim());

  SurveyLocationMap copyWith({
    String? address,
    String? photoPath,
    String? mapStyle,
    int? zoomLevel,
    double? longitude,
    double? latitude,
    bool clearCoordinates = false,
    String? matchedAddress,
    String? captureAddress,
    bool? manual,
  }) => SurveyLocationMap(
    address: address ?? this.address,
    photoPath: photoPath ?? this.photoPath,
    mapStyle: mapStyle ?? this.mapStyle,
    zoomLevel: zoomLevel ?? this.zoomLevel,
    longitude: clearCoordinates ? null : longitude ?? this.longitude,
    latitude: clearCoordinates ? null : latitude ?? this.latitude,
    matchedAddress: matchedAddress ?? this.matchedAddress,
    captureAddress: captureAddress ?? this.captureAddress,
    manual: manual ?? this.manual,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': 1,
    'address': address,
    'photoPath': photoPath,
    'mapStyle': mapStyle,
    'zoomLevel': zoomLevel,
    'longitude': longitude,
    'latitude': latitude,
    'matchedAddress': matchedAddress,
    'captureAddress': captureAddress,
    'manual': manual,
  };

  factory SurveyLocationMap.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const FormatException('위치도 데이터 버전이 다릅니다. 원본을 유지합니다.');
    }
    return SurveyLocationMap(
      address: json['address'] as String? ?? '',
      photoPath: json['photoPath'] as String? ?? '',
      mapStyle: json['mapStyle'] == 'SKYVIEW' ? 'SKYVIEW' : 'HYBRID',
      zoomLevel: ((json['zoomLevel'] as num?)?.toInt() ?? 4).clamp(0, 14).toInt(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      matchedAddress: json['matchedAddress'] as String? ?? '',
      captureAddress: json['captureAddress'] as String? ?? '',
      manual: json['manual'] as bool? ?? false,
    );
  }
}

class SurveyMapStorage {
  SurveyMapStorage._();

  static String key(String projectId, String discipline, String surveyId) =>
      'fieldone_survey_map_v1_${Uri.encodeComponent(projectId)}_'
      '${Uri.encodeComponent(discipline)}_${Uri.encodeComponent(surveyId)}';

  static Future<SurveyLocationMap> read(
    String projectId, String discipline, String surveyId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key(projectId, discipline, surveyId));
    if (raw == null) return const SurveyLocationMap();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('위치도 저장자료가 손상됐습니다. 덮어쓰지 않습니다.');
    }
    return SurveyLocationMap.fromJson(decoded);
  }

  static Future<void> save(
    String projectId, String discipline, String surveyId,
    SurveyLocationMap map,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(key(projectId, discipline, surveyId),
        jsonEncode(map.toJson()))) {
      throw StateError('위치도 저장에 실패했습니다.');
    }
  }
}

class SurveyLocationMapPage extends StatefulWidget {
  const SurveyLocationMapPage({
    super.key,
    required this.projectId,
    required this.discipline,
    required this.surveyId,
    required this.title,
  });

  final String projectId;
  final String discipline;
  final String surveyId;
  final String title;

  @override
  State<SurveyLocationMapPage> createState() => _SurveyLocationMapPageState();
}

class _SurveyLocationMapPageState extends State<SurveyLocationMapPage> {
  final TextEditingController _address = TextEditingController();
  SurveyLocationMap _map = const SurveyLocationMap();
  bool _loaded = false;
  bool _locked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final map = await SurveyMapStorage.read(
        widget.projectId, widget.discipline, widget.surveyId);
      if (!mounted) return;
      setState(() {
        _map = map;
        _address.text = map.address;
        _loaded = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _loaded = true; _locked = true; });
      _message('기존 위치도 자료를 보호하기 위해 저장을 잠갔습니다: $error');
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _persist(SurveyLocationMap updated) async {
    if (_locked) return false;
    try {
      await SurveyMapStorage.save(
        widget.projectId, widget.discipline, widget.surveyId, updated);
      if (!mounted) return false;
      setState(() => _map = updated);
      return true;
    } catch (error) {
      _message('위치도 저장 실패: $error');
      return false;
    }
  }

  Future<void> _saveAddress() async {
    if (await _persist(_map.copyWith(address: _address.text.trim()))) {
      _message('주소와 위치도 정보가 저장되었습니다.');
    }
  }

  Future<void> _checkServer() async {
    final key = await KakaoMapService.loadJavaScriptKey();
    _message(key == null
      ? '카카오 JavaScript 키가 없습니다. 「주소로 위성 위치도 만들기」에서 등록하세요.'
      : '카카오 JavaScript 키 등록됨. 위성도 화면에서 실제 SDK 연결을 확인하세요. (Cloud Run 미사용)');
  }

  Future<void> _createMap() async {
    if (kIsWeb) {
      _message('웹에서는 위치도 사진 등록을 사용하세요. 자동 위성도 캡처는 Android 앱에서 지원합니다.');
      return;
    }
    final query = _address.text.trim();
    if (query.isEmpty) {
      _message('정확한 지번주소 또는 도로명주소를 먼저 입력해 주세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final result = await Navigator.push<KakaoSatelliteMapResult>(
        context,
        MaterialPageRoute(builder: (_) => KakaoSatelliteMapPage(
          address: query,
          // On address changes, never reuse coordinates from the old address.
          longitude: _map.address.trim() == query ? _map.longitude : null,
          latitude: _map.address.trim() == query ? _map.latitude : null,
          zoomLevel: _map.zoomLevel,
          mapStyle: _map.mapStyle,
        )),
      );
      if (!mounted || result == null) return;
      final oldPath = _map.photoPath;
      final photo = await PhotoStorage.saveBytes(
        result.imageBytes,
        siteId: '${widget.projectId}_${widget.discipline}_${widget.surveyId}',
        slot: 1,
      );
      final updated = _map.copyWith(
        address: query,
        photoPath: photo,
        longitude: result.longitude,
        latitude: result.latitude,
        zoomLevel: result.zoomLevel,
        matchedAddress: result.matchedAddress,
        captureAddress: query,
        manual: false,
      );
      if (await _persist(updated)) {
        if (oldPath.isNotEmpty && oldPath != photo) {
          await PhotoStorage.deleteManaged(oldPath);
        }
        _message('카카오 위성 위치도가 저장되었습니다.');
      } else {
        await PhotoStorage.deleteManaged(photo);
      }
    } catch (error) {
      _message('위성 위치도 생성 실패: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickImage() async {
    setState(() => _busy = true);
    try {
      final photo = await PhotoStorage.pickAndSave(
        source: ImageSource.gallery,
        siteId: '${widget.projectId}_${widget.discipline}_${widget.surveyId}',
        slot: 1,
      );
      if (photo == null) return;
      final oldPath = _map.photoPath;
      final updated = _map.copyWith(
        address: _address.text.trim(), photoPath: photo,
        clearCoordinates: true,
        matchedAddress: '', captureAddress: _address.text.trim(),
        manual: true,
      );
      if (await _persist(updated)) {
        if (oldPath.isNotEmpty && oldPath != photo) {
          await PhotoStorage.deleteManaged(oldPath);
        }
        _message('직접 선택한 위치도 이미지가 저장되었습니다.');
      } else {
        await PhotoStorage.deleteManaged(photo);
      }
    } catch (error) {
      _message('위치도 이미지 등록 실패: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final oldPath = _map.photoPath;
    if (await _persist(_map.copyWith(
      photoPath: '', clearCoordinates: true,
      matchedAddress: '', captureAddress: '', manual: false,
    ))) {
      await PhotoStorage.deleteManaged(oldPath);
      _message('해당 조사건의 위치도만 삭제했습니다.');
    }
  }

  Future<void> _updateStyle(String style) async {
    if (await _persist(_map.copyWith(mapStyle: style))) {
      if (_map.longitude != null && _map.latitude != null) {
        _message('지도 스타일을 저장했습니다. 새 지도로 다시 만들면 적용됩니다.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('조사 위치도 등록'),
      actions: [TextButton(onPressed: _loaded && !_locked && !_busy ? _saveAddress : null,
        child: const Text('주소 저장'))]),
    body: SafeArea(top: false, minimum: const EdgeInsets.only(bottom: 72),
      child: !_loaded
        ? const Center(child: CircularProgressIndicator())
        : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 88), children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text('기계·전기·건축·준설 각 조사건의 위치도를 별도로 저장합니다.'),
          if (_locked) const ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('기존 위치도 데이터 오류 · 저장 잠금'),
          ),
          const SizedBox(height: 16),
          TextField(controller: _address, enabled: !_locked && !_busy,
            decoration: const InputDecoration(
              labelText: '지번주소 또는 도로명주소',
              hintText: '예: 전남 무안군 ○○리 123',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          Card(child: Padding(padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('조사 위치도 · 사진 1',
                  style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                AspectRatio(aspectRatio: 16 / 9,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8)),
                    clipBehavior: Clip.antiAlias,
                    child: PhotoStorage.exists(_map.photoPath)
                      ? FieldPhotoView(_map.photoPath, fit: BoxFit.cover)
                      : const Center(child: Column(mainAxisSize: MainAxisSize.min,
                          children: [Icon(Icons.map_outlined, size: 42),
                            Text('등록된 위치도가 없습니다.')]))),
                ),
                if (PhotoStorage.exists(_map.photoPath) &&
                    !_map.manual && _address.text.trim() != _map.captureAddress.trim())
                  const Padding(padding: EdgeInsets.only(top: 8),
                    child: Text('주소가 변경됐습니다. 현재 이미지는 이전 위치도이며 새 주소의 지도 생성 후 사용하세요.',
                      style: TextStyle(color: Colors.deepOrange))),
                if (_map.matchedAddress.isNotEmpty)
                  Text('지도 검색주소: ${_map.matchedAddress}'),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'HYBRID',
                      icon: Icon(Icons.layers_outlined), label: Text('위성+지명')),
                    ButtonSegment(value: 'SKYVIEW',
                      icon: Icon(Icons.satellite_alt_outlined), label: Text('순수 위성')),
                  ],
                  selected: {_map.mapStyle},
                  onSelectionChanged: _locked || _busy ? null : (value) =>
                    _updateStyle(value.first),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(onPressed: _locked || _busy ? null : _createMap,
                  icon: const Icon(Icons.location_searching),
                  label: const Text('주소로 위성 위치도 만들기')),
                const SizedBox(height: 10),
                OutlinedButton.icon(onPressed: _locked || _busy ? null : _pickImage,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('갤러리에서 위치도 등록')),
                const SizedBox(height: 10),
                OutlinedButton.icon(onPressed: _locked || _busy ? null : _checkServer,
                  icon: const Icon(Icons.network_check_outlined),
                  label: const Text('카카오 지도 키 상태 확인')),
                if (_map.photoPath.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(onPressed: _locked || _busy ? null : _remove,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('위치도 삭제')),
                ],
                if (_busy) const Padding(padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator())),
                const SizedBox(height: 10),
                const Text('카카오 키·도메인 오류 또는 캡처 실패 시 휴대전화 스크린샷을 찍어 갤러리에서 등록하세요. '
                    '이때는 갤러리에서 직접 등록하세요. 전기·건축 위치도는 조사별로 저장되며 '
                    '현 단계에서는 기계 출장복명서에 자동 합쳐지지 않습니다.'),
              ],
            ),
          )),
        ])),
  );
}
