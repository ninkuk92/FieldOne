import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'kakao_map_service.dart';

class KakaoSatelliteMapResult {
  const KakaoSatelliteMapResult({
    required this.imageBytes,
    required this.longitude,
    required this.latitude,
    required this.zoomLevel,
    required this.matchedAddress,
  });

  final Uint8List imageBytes;
  final double longitude;
  final double latitude;
  final int zoomLevel;
  final String matchedAddress;
}

class KakaoSatelliteMapPage extends StatefulWidget {
  const KakaoSatelliteMapPage({
    super.key,
    this.address = '',
    this.longitude,
    this.latitude,
    required this.zoomLevel,
    required this.mapStyle,
  });

  final String address;
  final double? longitude;
  final double? latitude;
  final int zoomLevel;
  final String mapStyle;

  @override
  State<KakaoSatelliteMapPage> createState() => _KakaoSatelliteMapPageState();
}

class _KakaoSatelliteMapPageState extends State<KakaoSatelliteMapPage> {
  static const _captureChannel = MethodChannel('fieldone/map_capture');
  final _mapKey = GlobalKey();
  final _jsKeyController = TextEditingController();
  late final WebViewController _controller;
  Timer? _timeout;
  bool _ready = false;
  bool _tilesReady = false;
  bool _saving = false;
  bool _requiresKey = false;
  String _message = '카카오맵을 준비하고 있습니다.';
  double? _latitude;
  double? _longitude;
  int _zoomLevel = 4;
  String _matchedAddress = '';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xffe7ebed))
      ..setHorizontalScrollBarEnabled(false)
      ..setVerticalScrollBarEnabled(false)
      ..addJavaScriptChannel('SatelliteMapChannel', onMessageReceived: _receive)
      ..setNavigationDelegate(NavigationDelegate(
        onWebResourceError: (error) {
          if (error.isForMainFrame == true) _show('지도 화면 열기 실패: ${error.description}');
        },
      ));
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final key = await KakaoMapService.loadJavaScriptKey();
    if (!mounted) return;
    if (key == null) {
      setState(() { _requiresKey = true; _message = '카카오 JavaScript 키를 등록해야 합니다.'; });
      return;
    }
    await _showMap(key);
  }

  Future<void> _showMap(String key) async {
    setState(() {
      _requiresKey = false;
      _ready = false;
      _tilesReady = false;
      _message = '카카오 SDK와 위성지도를 불러오는 중입니다.';
    });
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 45), () {
      if ((!_ready || !_tilesReady) && mounted) _show('카카오맵 연결이 지연되고 있습니다. JavaScript 키·등록 도메인·인터넷·무료 쿼터를 확인하세요.');
    });
    try {
      await _controller.loadHtmlString(
        KakaoMapService.mapHtml(
          javascriptKey: key,
          address: widget.address,
          longitude: widget.longitude,
          latitude: widget.latitude,
          zoomLevel: widget.zoomLevel,
          mapStyle: widget.mapStyle,
        ),
        baseUrl: KakaoMapService.registeredOrigin,
      );
    } catch (error) {
      _show('카카오 지도 표시 실패: $error');
    }
  }

  Future<void> _saveKey() async {
    try {
      await KakaoMapService.saveJavaScriptKey(_jsKeyController.text);
      if (!mounted) return;
      await _showMap(_jsKeyController.text.trim());
    } catch (error) { _show('카카오 키 설정 실패: $error'); }
  }

  void _receive(JavaScriptMessage message) {
    final raw = message.message;
    final separator = raw.indexOf('|');
    final kind = separator < 0 ? raw : raw.substring(0, separator);
    final value = separator < 0 ? '' : raw.substring(separator + 1);
    if (kind == 'ERROR') { _show(value); return; }
    if (kind == 'TILES_PENDING') {
      if (mounted) setState(() => _tilesReady = false);
      return;
    }
    if (kind == 'TILES_READY') {
      if (mounted) setState(() => _tilesReady = true);
      if (_ready) _timeout?.cancel();
      return;
    }
    if (kind != 'MAP') return;
    try {
      final data = jsonDecode(value) as Map<String, dynamic>;
      final lat = (data['latitude'] as num).toDouble();
      final lng = (data['longitude'] as num).toDouble();
      if (!lat.isFinite || !lng.isFinite || lat.abs() > 90 || lng.abs() > 180) return;
      if (!mounted) return;
      setState(() {
        _ready = true;
        _latitude = lat;
        _longitude = lng;
        _zoomLevel = ((data['zoomLevel'] as num?)?.toInt() ?? widget.zoomLevel).clamp(1, 14).toInt();
        _matchedAddress = data['matchedAddress']?.toString() ?? widget.address;
        _message = '지도를 이동·확대할 수 있습니다. 저장하려면 「위성도 저장」을 누르세요.';
      });
      if (_tilesReady) _timeout?.cancel();
    } catch (_) { _show('지도 좌표 응답을 처리하지 못했습니다.'); }
  }

  void _show(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
    if (mounted) setState(() => _message = value);
  }

  Future<void> _saveMap() async {
    final lat = _latitude, lng = _longitude;
    if (!_ready || !_tilesReady || lat == null || lng == null || _saving) return;
    final box = _mapKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) { _show('지도 화면 영역을 찾을 수 없습니다.'); return; }
    setState(() => _saving = true);
    try {
      // PixelCopy captures only this app's visible map area. It does not
      // download, modify, scrape, or stitch individual Kakao map tiles.
      final origin = box.localToGlobal(Offset.zero);
      final scale = View.of(context).devicePixelRatio;
      final data = await _captureChannel.invokeMethod<Uint8List>(
        'capture', <String, int>{
          'x': (origin.dx * scale).round(),
          'y': (origin.dy * scale).round(),
          'width': (box.size.width * scale).round(),
          'height': (box.size.height * scale).round(),
        },
      );
      if (data == null || data.isEmpty) throw StateError('지도 이미지가 비어 있습니다.');
      if (!mounted) return;
      Navigator.of(context).pop(KakaoSatelliteMapResult(
        imageBytes: data,
        longitude: lng,
        latitude: lat,
        zoomLevel: _zoomLevel,
        matchedAddress: _matchedAddress,
      ));
    } on PlatformException catch (error) {
      _show('위성도 저장 실패 (${error.code}). 화면을 직접 캡처한 후 갤러리에서 등록할 수도 있습니다.');
    } catch (error) {
      _show('위성도 저장 실패: $error. 화면을 캡처해 갤러리에서 등록할 수 있습니다.');
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _jsKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('카카오 위성 위치도'),
        actions: [
          IconButton(
            tooltip: '카카오맵 다시 연결',
            onPressed: () async {
              final key = await KakaoMapService.loadJavaScriptKey();
              if (!mounted) return;
              if (key == null) {setState(() => _requiresKey = true);return;}
              await _showMap(key);
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: '카카오 JavaScript 키 설정',
            onPressed: () => setState(() => _requiresKey = true),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: _requiresKey
        ? SafeArea(child: ListView(padding: const EdgeInsets.all(20),children: [
            const Text('카카오맵 직접 연결 (Google Cloud 결제 불필요)',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            const SelectableText('1. developers.kakao.com에서 카카오맵 API 사용 설정 ON\n'
              '2. [앱] → [플랫폼 키] → [JavaScript 키] 확인\n'
              '3. 해당 키의 [JavaScript SDK 도메인]에 아래 주소 등록:\n'
              'https://fieldon-survey.vercel.app\n'
              '4. JavaScript 키만 아래에 입력 (REST/관리자 키 금지)\n'
              '5. 무료 쿼터 대상 앱인지 카카오에서 확인\n'
              '6. 연결 안 되면 오른쪽 상단 새로고침을 눌러 재시도'),
            const SizedBox(height: 12),
            TextField(controller: _jsKeyController,
              decoration: const InputDecoration(labelText: '카카오 JavaScript 키', border: OutlineInputBorder()),
              autocorrect: false, enableSuggestions: false,
            ),
            const SizedBox(height: 10),
            FilledButton(onPressed: _saveKey, child: const Text('키 저장하고 지도 연결')),
            const SizedBox(height: 12),
            const Text('키는 이 휴대전화에만 저장됩니다. 지도 제공 조건과 저작권 표시를 준수하세요. 다른 기기에서는 키를 다시 설정해야 합니다.'),
          ]))
        : SafeArea(child: Column(children: [
            const SizedBox(height: 8),
            // Height adapts to portrait, landscape and foldable devices.
            // A fixed AspectRatio caused RenderFlex overflow on short screens.
            Expanded(child: SizedBox(key: _mapKey,
              child: WebViewWidget(controller: _controller))),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_message, maxLines: 3, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _ready && _tilesReady && !_saving ? _saveMap : null,
                  icon: Icon(_saving ? Icons.hourglass_empty : Icons.save_alt_outlined),
                  label: Text(_saving ? '저장 중...' : '위성도 저장·적용'),
                ),
              ]),
            ),
          ])),
    );
  }
}
