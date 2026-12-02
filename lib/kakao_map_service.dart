import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The Kakao Maps JavaScript key is a browser-facing key, NOT a REST/Admin key.
/// No Google Cloud Run or private API keys are needed for this SDK map.
class KakaoMapService {
  KakaoMapService._();

  static const preferencesKey = 'fieldone_kakao_js_key';
  static const registeredOrigin = 'https://fieldon-survey.vercel.app/';

  static bool isValidJsKey(String key) =>
      RegExp(r'^[A-Za-z0-9_-]{16,128}$').hasMatch(key.trim());

  static Future<String?> loadJavaScriptKey() async {
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(preferencesKey)?.trim() ?? '';
    return isValidJsKey(value) ? value : null;
  }

  static Future<void> saveJavaScriptKey(String key) async {
    final cleanKey = key.trim();
    if (!isValidJsKey(cleanKey)) {
      throw const FormatException('유효한 카카오 JavaScript 키를 입력해 주세요. REST/관리자 키는 사용할 수 없습니다.');
    }
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(preferencesKey, cleanKey)) {
      throw StateError('카카오 키 저장에 실패했습니다.');
    }
  }

  /// HTML runs in the WebView under the Kakao-registered `registeredOrigin`.
  /// This is NOT a Kakao tile downloader; the official Maps JavaScript SDK
  /// draws the map and performs address geocoding in the user's WebView.
  static String mapHtml({
    required String javascriptKey,
    required String address,
    double? longitude,
    double? latitude,
    required int zoomLevel,
    required String mapStyle,
  }) {
    if (!isValidJsKey(javascriptKey)) throw const FormatException('카카오 JavaScript 키 설정이 필요합니다.');
    final safeAddress = jsonEncode(address.trim()).replaceAll('</', r'<\/');
    // Corrupt/legacy coordinates must never become NaN or Infinity in JS.
    final validLat = latitude != null && latitude.isFinite && latitude.abs() <= 90;
    final validLng = longitude != null && longitude.isFinite && longitude.abs() <= 180;
    final safeLat = validLat && validLng ? latitude!.toStringAsFixed(7) : 'null';
    final safeLng = validLat && validLng ? longitude!.toStringAsFixed(7) : 'null';
    final safeStyle = mapStyle == 'SKYVIEW' ? 'SKYVIEW' : 'HYBRID';
    final safeZoom = zoomLevel.clamp(1, 14).toInt();
    final key = Uri.encodeQueryComponent(javascriptKey.trim());
    return '''<!DOCTYPE html>
<html lang="ko"><head><meta charset="UTF-8" />
<meta name="viewport" content="width=device-width,initial-scale=1,user-scalable=no" />
<style>
html,body,#map {margin:0; padding:0; width:100%;height:100%;background:#e5e7eb;overflow:hidden;}
#note{position:absolute;top:8px;left:8px;right:8px;background:#fffdf2ec;padding:8px;
font:12px sans-serif;border-radius:6px;pointer-events:none;z-index:10;}
#credit{position:absolute;left:5px;bottom:25px;padding:2px 4px;background:#ffffffed;
font:10px sans-serif;color:#111;z-index:10;pointer-events:none;}
</style></head><body>
<div id="map"></div><div id="note">카카오 위성지도 · 드래그와 확대/축소 가능</div>
<div id="credit">출처: 카카오맵 스카이뷰 (map.kakao.com) · 원본 저작권 표시 유지</div>
<script>
function send(kind,payload){
  try {SatelliteMapChannel.postMessage(kind + '|' +
       (typeof payload === 'string' ? payload : JSON.stringify(payload)));} catch(e){}
}
function fail(msg){send('ERROR',msg);document.getElementById('note').textContent=msg;}
window.onerror=function(message){fail('지도 스크립트 오류: '+message);return false;};
</script>
<script src="https://dapi.kakao.com/v2/maps/sdk.js?appkey=$key&libraries=services&autoload=false"
 onerror="fail('카카오 지도 SDK 불러오기 실패: 네트워크·JavaScript 키·등록 도메인을 확인하세요.')"></script>
<script>
(function(){
 if(!window.kakao || !kakao.maps) {fail('카카오 지도를 시작할 수 없습니다. API 키 및 도메인을 확인하세요.'); return;}
 kakao.maps.load(function(){
   var lat=$safeLat, lng=$safeLng, query=$safeAddress;
   var level=$safeZoom, kind='$safeStyle', marker=null, map=null, matched='';
   var box=document.getElementById('map');
   var center=new kakao.maps.LatLng(lat===null?36.5:lat,lng===null?127.8:lng);
   map=new kakao.maps.Map(box, {center:center,level:level,
        mapTypeId:kind==='SKYVIEW'?kakao.maps.MapTypeId.SKYVIEW:kakao.maps.MapTypeId.HYBRID});
   function publish(){
     var c=map.getCenter();
     send('MAP',{latitude:c.getLat(),longitude:c.getLng(),
       zoomLevel:map.getLevel(),matchedAddress:matched});
   }
   function moveTo(x,y,addressText){
     if(!isFinite(x)||!isFinite(y)||Math.abs(y)>90||Math.abs(x)>180){
       fail('잘못된 지도 좌표입니다. 주소를 다시 확인해 주세요.');return;
     }
     matched=addressText||query;
     var pos=new kakao.maps.LatLng(y,x);
     send('TILES_PENDING','ok');
     map.setCenter(pos);
     if(marker){marker.setMap(null);}
     marker=new kakao.maps.Marker({position:pos,map:map});
     publish();
   }
   kakao.maps.event.addListener(map,'dragend',function(){send('TILES_PENDING','ok');publish();});
   kakao.maps.event.addListener(map,'zoom_changed',function(){send('TILES_PENDING','ok');publish();});
   kakao.maps.event.addListener(map,'tilesloaded',function(){send('TILES_READY','ok');});
   function searchPlace(){
     // Field site names (e.g. a pumping station) may not be valid road addresses.
     var places=new kakao.maps.services.Places();
     places.keywordSearch(query,function(results,status){
       if(status===kakao.maps.services.Status.OK&&results.length){
         var r=results[0];moveTo(parseFloat(r.x),parseFloat(r.y),r.place_name||query);
       }else{fail('주소·시설명 검색 결과가 없습니다. 지번주소 또는 도로명주소를 확인해 주세요.');}
     });
   }
   if(lat!==null && lng!==null) {moveTo(lng,lat,query);}
   else if(query.length){
     var coder=new kakao.maps.services.Geocoder();
     coder.addressSearch(query,function(results,status){
       if(status===kakao.maps.services.Status.OK && results.length){
         var r=results[0]; moveTo(parseFloat(r.x),parseFloat(r.y),r.address_name||query);
       } else {searchPlace();}
     });
   } else {fail('주소 또는 좌표가 없습니다.');}
 });
})();
</script></body></html>''';
  }
}
