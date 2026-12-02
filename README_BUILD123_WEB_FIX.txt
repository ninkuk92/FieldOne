FieldOne BUILD123: embedded WebView crash avoidance (2026-10-15)

Observed: Flutter BUILD122 Android emulator shows a red assertion
  framework.dart: '_dependents.isEmpty': is not true
when clicking the 'Start Web Field Survey' button.

Change:
  - lib/main.dart: main web button now calls
    FieldOneWebPage.openInExternalBrowser(context) rather than Navigator.push(WebViewWidget).
  - app-bar web shortcut uses the same safe browser path.
  - Existing Android native method channel openWebsite uses ACTION_VIEW and checks official HTTPS host.
  - Native mechanical/electrical/building surveys are untouched.
  - Version bumped to 0.9.6+123 for easy identification.

This avoids the crashing embedded viewer. The full Flutter stack trace was not
available, so it does NOT identify/fix the underlying WebView/Flutter lifecycle bug.
External browser storage is separate from Flutter and embedded WebView storage;
back up and import JSON if required.

To patch existing BUILD122 project without replacing files, use:
  powershell -NoProfile -ExecutionPolicy Bypass -File .\FieldOne_FIX_WEB_BUTTON.ps1
Then:
  flutter build apk --debug
  flutter devices
  flutter run -d emulator-5554 --debug
(or install APK without rebuilding with 'adb install -r ...').

Validation in this environment: static source checks and archive checks only.
No Flutter SDK/Android emulator is available here, so runtime success is NOT verified.
