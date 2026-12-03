@echo off
setlocal EnableExtensions
chcp 65001 >nul
cd /d "%~dp0"
title FieldOne BUILD148 - TEST APK
if not exist "pubspec.yaml" (
  echo ERROR: Extract all files from ZIP. pubspec.yaml missing.
  pause
  exit /b 1
)
if not exist "BUILD148_APK_BUILDER.ps1" (
  echo ERROR: BUILD148_APK_BUILDER.ps1 missing.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0BUILD148_APK_BUILDER.ps1" -Mode TEST
set "EXIT_CODE=%ERRORLEVEL%"
echo.
if "%EXIT_CODE%"=="0" (
  echo [SUCCESS] BUILD148 TEST APK
  explorer.exe /select,"%CD%\FieldOne_BUILD148_TEST.apk"
) else (
  echo [FAILED] Check BUILD148_TEST_BUILD_LOG.txt and BUILD148_TEST_RESULT.txt
)
echo.
pause
exit /b %EXIT_CODE%
