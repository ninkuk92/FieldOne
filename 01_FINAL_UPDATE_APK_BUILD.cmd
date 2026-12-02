@echo off
setlocal EnableExtensions
chcp 65001 >nul
cd /d "%~dp0"
title FieldOne BUILD135 - FINAL APK
if not exist "pubspec.yaml" (
  echo ERROR: Extract all files from ZIP. pubspec.yaml missing.
  pause
  exit /b 1
)
if not exist "BUILD135_APK_BUILDER.ps1" (
  echo ERROR: BUILD135_APK_BUILDER.ps1 missing.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0BUILD135_APK_BUILDER.ps1" -Mode FINAL
set "EXIT_CODE=%ERRORLEVEL%"
echo.
if "%EXIT_CODE%"=="0" (
  echo [SUCCESS] BUILD135 FINAL APK
  explorer.exe /select,"%CD%\FieldOne_BUILD135_FINAL_SIGNED.apk"
) else (
  echo [FAILED] Check BUILD135_FINAL_BUILD_LOG.txt and BUILD135_FINAL_RESULT.txt
)
echo.
pause
exit /b %EXIT_CODE%
