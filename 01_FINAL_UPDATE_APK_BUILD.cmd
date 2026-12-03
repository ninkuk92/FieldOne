@echo off
setlocal EnableExtensions
chcp 65001 >nul
cd /d "%~dp0"
title FieldOne BUILD147 - FINAL APK
if not exist "pubspec.yaml" (
  echo ERROR: Extract all files from ZIP. pubspec.yaml missing.
  pause
  exit /b 1
)
if not exist "BUILD147_APK_BUILDER.ps1" (
  echo ERROR: BUILD147_APK_BUILDER.ps1 missing.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0BUILD147_APK_BUILDER.ps1" -Mode FINAL
set "EXIT_CODE=%ERRORLEVEL%"
echo.
if "%EXIT_CODE%"=="0" (
  echo [SUCCESS] BUILD147 FINAL APK
  explorer.exe /select,"%CD%\FieldOne_BUILD147_FINAL_SIGNED.apk"
) else (
  echo [FAILED] Check BUILD147_FINAL_BUILD_LOG.txt and BUILD147_FINAL_RESULT.txt
)
echo.
pause
exit /b %EXIT_CODE%
