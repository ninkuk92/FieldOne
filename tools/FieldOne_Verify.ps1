# FieldOne BUILD120 Windows Flutter/Android verification
# Run via 01_FIELDONE_VERIFY_ON_NOTEBOOK.bat. Requires PowerShell 5.1+.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectRoot
$LogDir = Join-Path $ProjectRoot 'verification_logs'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$Stamp = (Get-Date).ToString('yyyyMMdd_HHmmss')
$LogFile = Join-Path $LogDir ("FieldOne_BUILD120_" + $Stamp + '.log')
$SummaryFile = Join-Path $LogDir 'LATEST_RESULT.txt'
$Summary = [System.Collections.Generic.List[string]]::new()

function Say([string] $message) {
    Write-Host $message
    Add-Content -LiteralPath $LogFile -Value $message -Encoding UTF8
}
function Result([string] $message) {
    $Summary.Add($message)
    Say $message
}
function Finish([int] $code) {
    Set-Content -LiteralPath $SummaryFile -Value ($Summary -join "`r`n") -Encoding UTF8
    Say ("Log: " + $LogFile)
    Say ("Result: " + $SummaryFile)
    exit $code
}
function Check-Command([string] $name) {
    return (Get-Command $name -ErrorAction SilentlyContinue)
}

Say 'FieldOne / BUILD120 Notebook Verification'
Say ('Start: ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
Say ('Project: ' + $ProjectRoot)
Say 'Do not rename Android applicationId or reset existing signing key.'
Say '------------------------------------------------------'

# Locate Flutter; prefer direct executable so local.properties can be generated.
$script:FlutterExe = $null
$script:Prefix = @()
foreach ($candidate in @(
    (Join-Path $ProjectRoot '.fvm/flutter_sdk/bin/flutter.bat'),
    (Join-Path $env:USERPROFILE 'development/flutter/bin/flutter.bat'),
    (Join-Path $env:USERPROFILE 'flutter/bin/flutter.bat'),
    'C:\src\flutter\bin\flutter.bat',
    'C:\flutter\bin\flutter.bat'
)) {
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        $script:FlutterExe = (Resolve-Path -LiteralPath $candidate).Path
        break
    }
}
if (-not $script:FlutterExe -and $env:FLUTTER_ROOT) {
    $candidate = Join-Path $env:FLUTTER_ROOT 'bin/flutter.bat'
    if (Test-Path -LiteralPath $candidate) { $script:FlutterExe = $candidate }
}
if (-not $script:FlutterExe -and $env:FLUTTER_HOME) {
    $candidate = Join-Path $env:FLUTTER_HOME 'bin/flutter.bat'
    if (Test-Path -LiteralPath $candidate) { $script:FlutterExe = $candidate }
}
if (-not $script:FlutterExe) {
    $found = Check-Command 'flutter'
    if ($found) { $script:FlutterExe = $found.Source }
}
if (-not $script:FlutterExe) {
    $found = Check-Command 'fvm'
    if ($found) {
        $script:FlutterExe = $found.Source
        $script:Prefix = @('flutter')
    }
}
if (-not $script:FlutterExe) {
    Result '[FAILED] Flutter not found.'
    Say 'Install Flutter and add flutter\\bin to PATH, or set FLUTTER_ROOT.'
    Say 'Expected baseline is Flutter 3.44.0. Check docs before upgrading Flutter.'
    Finish 2
}
Say ('Flutter command: ' + $script:FlutterExe + ' ' + ($script:Prefix -join ' '))

function RunFlutter([string] $title, [string[]] $arguments) {
    Say ('[RUN] ' + $title + ': flutter ' + ($arguments -join ' '))
    $allArgs = @($script:Prefix) + @($arguments)
    $code = 1
    # Windows PowerShell 5.1 wraps native stderr as ErrorRecord. Flutter analyze
    # writes its informational summary (e.g. "82 issues found") to stderr even
    # when --no-fatal-warnings/--no-fatal-infos were supplied. With
    # $ErrorActionPreference='Stop' this is wrongly thrown as an exception.
    # Temporarily allow stderr so only the REAL native process exit code decides.
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $global:LASTEXITCODE = 0
        & $script:FlutterExe @allArgs 2>&1 | ForEach-Object {
            $line = $_.ToString()
            Write-Host $line
            Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
        }
        $code = $global:LASTEXITCODE
    } catch {
        Say ('[EXCEPTION] ' + $_.Exception.Message)
        $code = 1
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
    if ($null -eq $code) { $code = 1 }
    if ($code -ne 0) {
        Result ('[FAILED] ' + $title + ' (exit=' + $code + ')')
        Finish 1
    }
    Result ('[PASSED] ' + $title)
}

# Android SDK: explicit env vars or Android Studio default install location.
$androidCandidates = @($env:ANDROID_SDK_ROOT, $env:ANDROID_HOME,
    (Join-Path $env:LOCALAPPDATA 'Android/Sdk'),
    (Join-Path $env:USERPROFILE 'AppData/Local/Android/Sdk'))
$androidSdk = $null
foreach ($sdk in $androidCandidates) {
    if ($sdk -and (Test-Path -LiteralPath $sdk -PathType Container)) {
        $androidSdk = (Resolve-Path -LiteralPath $sdk).Path
        break
    }
}
if ($androidSdk) {
    $env:ANDROID_SDK_ROOT = $androidSdk
    $env:ANDROID_HOME = $androidSdk
    Say ('Android SDK: ' + $androidSdk)
} else {
    Say '[WARNING] Android SDK not automatically found; Flutter Doctor will diagnose.'
}
if (Check-Command 'java') {
    try { (& java -version 2>&1) | ForEach-Object { Say $_.ToString() } } catch { Say '[WARNING] java -version failed.' }
} else {
    Say '[WARNING] java command not in PATH. Android Studio bundled JDK may work.'
}

$flutterRoot = $null
if ((Split-Path -Leaf $script:FlutterExe) -match '^flutter(\.bat|\.cmd|\.exe)?$') {
    $flutterRoot = Split-Path -Parent (Split-Path -Parent $script:FlutterExe)
}
# Gradle's settings.gradle.kts requires android/local.properties with flutter.sdk.
# This file is per-PC only, so it is generated on the notebook after extraction.
$localProperties = Join-Path $ProjectRoot 'android/local.properties'
$props = @{}
if (Test-Path -LiteralPath $localProperties) {
    Get-Content -LiteralPath $localProperties | ForEach-Object {
        if ($_ -match '^([^#][^=]*)=(.*)$') { $props[$matches[1].Trim()] = $matches[2].Trim() }
    }
}
if ($flutterRoot) { $props['flutter.sdk'] = $flutterRoot.Replace('\','/') }
if ($androidSdk) { $props['sdk.dir'] = $androidSdk.Replace('\','/') }
if ($props.Count -gt 0) {
    $lines = @($props.Keys | Sort-Object | ForEach-Object { $_ + '=' + $props[$_] })
    [System.IO.File]::WriteAllLines($localProperties, [string[]]$lines, [System.Text.UTF8Encoding]::new($false))
    Say 'android/local.properties prepared for this notebook.'
}

RunFlutter 'Flutter version' @('--version')
RunFlutter 'Flutter doctor' @('doctor','-v')
RunFlutter 'Dependencies (pub get)' @('pub','get')
if (-not (Test-Path -LiteralPath (Join-Path $ProjectRoot 'pubspec.lock'))) {
    Result '[FAILED] pubspec.lock was not generated.'
    Finish 1
}
# Treat compile errors as fatal, but keep style warnings/information in the log.
# With these flags, infos/warnings are non-fatal. PowerShell native stderr must
# also be non-terminating; RunFlutter restores strict mode after each command.
RunFlutter 'Dart/Flutter static analysis (fatal errors only)' @('analyze','--no-fatal-infos','--no-fatal-warnings')
RunFlutter 'Flutter automated tests' @('test')

# This test APK has a DIFFERENT package identity and uses the standard debug key.
# Never touch the existing package or its data just to verify BUILD120.
Result '[SAFE MODE] Separate test package: com.example.field_report_mvp.notebooktest'
Say 'Debug build uses the standard Android debug key. Shared release signing files are NOT required.'
Say 'Existing installed app com.example.field_report_mvp remains untouched.'
# BUILD120 FIX04: Gradle 8.14.1 cannot run under Java 25; prefer an
# installed JDK 21 (or JDK 17). Android Studio's bundled JBR may be 25.
# This check only changes the Flutter JDK path; it does not change app identity,
# release signing, or existing on-device project data.
function Find-CompatibleJavaHome {
    $roots = New-Object System.Collections.Generic.List[string]
    foreach ($p in @($env:FIELDONE_JDK_HOME, $env:JDK21_HOME,
        $env:JAVA21_HOME, $env:JDK17_HOME, $env:JAVA_HOME, $env:JDK_HOME)) {
        if ($p -and -not $roots.Contains($p)) { $roots.Add($p) }
    }
    foreach ($p in @(
        'C:\Program Files\Eclipse Adoptium',
        'C:\Program Files\Microsoft',
        'C:\Program Files\Java',
        'C:\Program Files\Amazon Corretto',
        'C:\Program Files\Zulu',
        'C:\Program Files\BellSoft',
        'C:\Program Files\Semeru',
        'C:\Program Files\Android\Android Studio\jbr',
        'C:\makeapp',
        (Join-Path $env:USERPROFILE '.jdks'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Eclipse Adoptium')
    )) {
        if (Test-Path -LiteralPath $p -PathType Container) {
            if (-not $roots.Contains($p)) { $roots.Add($p) }
            # Include direct subfolders (Temurin, Zulu, Microsoft, etc.).
            Get-ChildItem -LiteralPath $p -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                if (-not $roots.Contains($_.FullName)) { $roots.Add($_.FullName) }
            }
        }
    }
    $valid = @()
    foreach ($p in $roots) {
        if (-not $p) { continue }
        $javaBin = Join-Path $p 'bin\java.exe'
        if (-not (Test-Path -LiteralPath $javaBin -PathType Leaf)) { continue }
        $oldErrorAction = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $versionOut = (& $javaBin -version 2>&1 | Out-String)
            if ($versionOut -match '(?i)(openjdk|java) version\s+"?(\d+)(?:\.|\s|\")') {
                $major = [int]$matches[2]
                if ($major -eq 21 -or $major -eq 17) {
                    $valid += [pscustomobject]@{ Path=$p; Major=$major; Version=$versionOut.Trim() }
                }
            }
        } catch {
            # Ignore bad installations; continue probing other candidates.
        } finally {
            $ErrorActionPreference = $oldErrorAction
        }
    }
    return @($valid | Sort-Object -Property @{Expression='Major';Descending=$true},Path -Unique | Select-Object -First 1)
}

$compatibleJdk = @(Find-CompatibleJavaHome) | Select-Object -First 1
if (-not $compatibleJdk) {
    Result '[BLOCKED] Android APK: Gradle 8.14.1 requires compatible Java; Java 25 is not supported.'
    Say 'The notebook appears to use Android Studio JBR 25.0.2.'
    Say 'Install JDK 21 (recommended) by running 04_INSTALL_JDK21_IF_NEEDED.bat.'
    Say 'Or manually install Temurin 21: https://adoptium.net/temurin/releases/?version=21'
    Say 'After JDK 21 installation, rerun 01_FIELDONE_VERIFY_ON_NOTEBOOK.bat.'
    Say 'Do NOT remove/reinstall your existing FieldOne app.'
    Finish 5
}
Say ('[JDK] Compatible Gradle Java located: ' + $compatibleJdk.Path)
Say ('[JDK] Java major version: ' + $compatibleJdk.Major)
$env:JAVA_HOME = $compatibleJdk.Path
$env:PATH = (Join-Path $compatibleJdk.Path 'bin') + ';' + $env:PATH
# Flutter may have a globally configured JDK from Android Studio (Java 25),
# which takes precedence over JAVA_HOME. Select the found version explicitly.
# This Flutter setting is saved for future builds, so flutter doctor remains sane.
RunFlutter 'Set Flutter JDK to compatible Java' @('config', ('--jdk-dir=' + $compatibleJdk.Path))
RunFlutter 'Verify Android toolchain JDK' @('doctor','-v')
RunFlutter 'Android debug APK build' @('build','apk','--debug')
$apk = Join-Path $ProjectRoot 'build/app/outputs/flutter-apk/app-debug.apk'
if (-not (Test-Path -LiteralPath $apk -PathType Leaf)) {
    Result '[FAILED] Flutter returned success but APK was not found.'
    Finish 1
}
$apkCopy = Join-Path $ProjectRoot 'FieldOne_BUILD120_SAFE_TEST.apk'
Copy-Item -LiteralPath $apk -Destination $apkCopy -Force
Result ('[PASSED] APK created: ' + $apkCopy)
Say 'Safe test APK has its own package name: it installs alongside the existing app.'
Finish 0
