import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// FieldOne web-v13 viewer inside the existing FieldReportApp.
/// It is intentionally a bridge, not a replacement for the native survey model.
/// A WebView has its own website storage; data are NOT synchronized to native projects.
class FieldOneWebPage extends StatefulWidget {
  const FieldOneWebPage({super.key});
  static const siteUrl = 'https://fieldon-survey.vercel.app';

  /// Opens the public website in the system browser, where browser-managed
  /// HWPX/XLSX blob downloads and file picker are more reliable than WebView.
  /// Website browser storage is NOT the same as in-app WebView storage.
  static Future<void> openInExternalBrowser(BuildContext context) async {
    try {
      await const MethodChannel('field_report/file_opener').invokeMethod<void>(
        'openWebsite',
        const <String, String>{'url': siteUrl},
      );
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('외부 브라우저 열기 실패: ${error.message ?? error.code}'),
      ));
    } on MissingPluginException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('웹 열기는 Android 앱에서 지원합니다. 상단 주소 복사를 이용하세요.'),
      ));
    }
  }


  @override
  State<FieldOneWebPage> createState() => _FieldOneWebPageState();
}

class _FieldOneWebPageState extends State<FieldOneWebPage> {
  late final WebViewController _web;
  int _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xfff4f7fb))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _error = error.description);
            }
          },
          onNavigationRequest: (request) async {
            final uri = Uri.tryParse(request.url);
            if (uri?.scheme == 'mailto') {
              final recipient = uri?.path.isNotEmpty == true
                  ? uri!.path
                  : 'ninkuk92@ekr.or.kr';
              final subject = uri?.queryParameters['subject'] ?? '필드원 건의사항';
              final body = uri?.queryParameters['body'] ?? '';
              // Existing app already contains share_plus. The user still selects
              // a mail application, verifies the recipient and taps Send.
              await SharePlus.instance.share(
                ShareParams(
                  subject: subject,
                  text: '수신: $recipient\n제목: $subject\n\n$body',
                  title: '이메일 앱을 선택해 수정 요청 발송',
                ),
              );
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(FieldOneWebPage.siteUrl));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('필드원 웹 현장조사'),
          actions: [
            IconButton(
              tooltip: '브라우저에서 열기 · HWPX/Excel 다운로드',
              icon: const Icon(Icons.open_in_browser),
              onPressed: () => FieldOneWebPage.openInExternalBrowser(context),
            ),
            IconButton(
              tooltip: '홈페이지 주소 복사',
              icon: const Icon(Icons.copy),
              onPressed: () async {
                await Clipboard.setData(
                  const ClipboardData(text: FieldOneWebPage.siteUrl),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('웹 주소 복사됨 · Chrome에서 열면 파일 다운로드 가능'),
                ));
              },
            ),
            IconButton(
              tooltip: '새로고침',
              icon: const Icon(Icons.refresh),
              onPressed: () => _web.reload(),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(children: [
          if (_progress < 100) LinearProgressIndicator(value: _progress / 100),
          if (_error != null)
            MaterialBanner(
              content: Text('웹 연결 오류: $_error'),
              actions: [
                TextButton(
                  onPressed: () {setState(() => _error = null); _web.reload();},
                  child: const Text('재시도'),
                ),
              ],
            ),
          const MaterialBanner(
            content: Text('웹·앱·Chrome의 저장자료는 서로 동기화되지 않습니다. 한글·Excel 출력은 우측 브라우저 버튼으로 여세요.'),
            actions: [SizedBox.shrink()],
          ),
          Expanded(child: WebViewWidget(controller: _web)),
        ]),
        ),
      );
}
