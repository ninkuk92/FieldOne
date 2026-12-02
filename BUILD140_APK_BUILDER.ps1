# FieldOne BUILD140 - Flutter APK build on Windows
# - TEST: separate debug APK, existing survey data untouched.
# - FINAL: release APK requires the ORIGINAL signing certificate.
[CmdletBinding()]
param([ValidateSet('TEST','FINAL')][string]$Mode = 'TEST')
$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $ProjectDir
$Log = Join-Path $ProjectDir "BUILD140_${Mode}_BUILD_LOG.txt"
$Result = Join-Path $ProjectDir "BUILD140_${Mode}_RESULT.txt"
$ExpectedOutput = Join-Path $ProjectDir ($(if ($Mode -eq 'TEST') { 'build\app\outputs\flutter-apk\app-debug.apk' } else { 'build\app\outputs\flutter-apk\app-release.apk' }))
$TargetName = if ($Mode -eq 'TEST') { 'FieldOne_BUILD140_TEST.apk' } else { 'FieldOne_BUILD140_FINAL_SIGNED.apk' }
$ApkOutput = Join-Path $ProjectDir $TargetName
$FlutterExe = $null
$lastStep = 'Preflight'

function Trace([string]$Message) {
    Write-Host $Message
    Add-Content -LiteralPath $Log -Encoding UTF8 -Value $Message
}
function Find-Flutter {
    $commands = @(Get-Command flutter.bat, flutter -ErrorAction SilentlyContinue)
    foreach ($command in $commands) {
        if ($command -and $command.Source -and (Test-Path -LiteralPath $command.Source -PathType Leaf)) {
            return $command.Source
        }
    }
    $roots = @(
        $env:FLUTTER_ROOT, $env:FLUTTER_HOME,
        'C:\flutter', 'C:\src\flutter', 'D:\flutter', 'D:\src\flutter', 'C:\tools\flutter',
        (Join-Path $env:USERPROFILE 'flutter'),
        (Join-Path $env:USERPROFILE 'development\flutter')
    )
    foreach ($r in $roots) {
        if (-not $r) { continue }
        $candidate = Join-Path $r 'bin\flutter.bat'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    return $null
}
function Invoke-Flutter([string]$Step, [string[]]$Arguments, [bool]$Required = $true) {
    $script:lastStep = $Step
    Trace "`n====== $Step ======"
    # Flutter/Gradle often prints diagnostic text to STDERR. The exit code determines success.
    $ErrorActionPreference = 'Continue'
    & $script:FlutterExe @Arguments 2>&1 | ForEach-Object {
        $line = $_.ToString()
        Write-Host $line
        Add-Content -LiteralPath $Log -Value $line -Encoding UTF8
    }
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0) {
        $message = "$Step failed (exit=$code). See $Log"
        if ($Required) { throw $message }
        Trace "WARNING: $message"
    }
}
function Verify-Signature([string]$ApkPath) {
    $script:lastStep = 'Verify APK signature'
    $sdk = $env:ANDROID_SDK_ROOT
    if (-not $sdk) { $sdk = $env:ANDROID_HOME }
    $tools = @(Get-ChildItem -LiteralPath (Join-Path $sdk 'build-tools') -Recurse -Filter 'apksigner.bat' -File -ErrorAction SilentlyContinue | Sort-Object FullName -Descending)
    if ($tools.Count -eq 0) { throw 'apksigner.bat not found under Android SDK build-tools.' }
    $signer = $tools[0].FullName
    Trace "`n====== Verify APK signature ======"
    $ErrorActionPreference = 'Continue'
    & $signer verify --verbose --print-certs $ApkPath 2>&1 | ForEach-Object {
        $line = $_.ToString()
        Write-Host $line
        Add-Content -LiteralPath $Log -Value $line -Encoding UTF8
    }
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0) { throw "APK signature validation failed (exit=$code)" }
}
$started = Get-Date
@(
    'FieldOne BUILD140 APK builder',
    "Mode: $Mode", "Started: $started", "Project: $ProjectDir",
    'BUILD140: GitHub CI synced + KRC standard cover/overview/summary + M/L/E split in building/electrical direct cost + dialog crash fix + price chips.',
    'No APK auto-install, no data deletion, no signing key regeneration.'
) | Set-Content -LiteralPath $Log -Encoding UTF8
Remove-Item -LiteralPath $Result -Force -ErrorAction SilentlyContinue
try {
    $gradle = Join-Path $ProjectDir 'android\app\build.gradle.kts'
    $pubspec = Join-Path $ProjectDir 'pubspec.yaml'
    if (-not (Test-Path -LiteralPath $pubspec) -or -not (Test-Path -LiteralPath $gradle)) {
        throw 'Project files missing. Extract full ZIP and run this .cmd from project folder.'
    }
    # Verify the app version from a single declared value, never a stale
    # hardcoded regular expression copied from a previous BUILD.
    $ExpectedAppVersion = '0.9.6+140'
    $pubText = Get-Content -LiteralPath $pubspec -Raw
    $versionPattern = '(?m)^\s*version:\s*' + [regex]::Escape($ExpectedAppVersion) + '\s*$'
    if ($pubText -notmatch $versionPattern) {
        $found = [regex]::Match($pubText, '(?m)^\s*version:\s*(\S+)\s*$')
        $actualVersion = if ($found.Success) { $found.Groups[1].Value } else { '(not found)' }
        throw "App version mismatch: pubspec.yaml declares '$actualVersion'; expected '$ExpectedAppVersion'."
    }
    Trace "Preflight OK: app version $ExpectedAppVersion"
    $gradleText = Get-Content -LiteralPath $gradle -Raw
    if ($gradleText -notmatch 'applicationId\s*=\s*"com\.example\.field_report_mvp"') {
        throw 'Unexpected Android applicationId. Stop to protect existing data.'
    }
    if ($Mode -eq 'TEST' -and $gradleText -notmatch 'applicationIdSuffix\s*=\s*"\.notebooktest"') {
        throw 'TEST package-isolation suffix is missing. No build performed.'
    }
    if ($Mode -eq 'FINAL') {
        # The original key stays on the user's notebook and is NEVER included in the ZIP.
        $keyPropertiesPath = Join-Path $ProjectDir 'android\key.properties'
        $keystorePath = Join-Path $ProjectDir 'android\fieldreport-shared.jks'
        if (-not (Test-Path -LiteralPath $keyPropertiesPath -PathType Leaf) -or
            -not (Test-Path -LiteralPath $keystorePath -PathType Leaf)) {
            throw 'Original signing files are missing: android\key.properties and android\fieldreport-shared.jks. Cannot make update-compatible FINAL APK. Do not generate a replacement key.'
        }
        $properties = Get-Content -LiteralPath $keyPropertiesPath
        $storeEntry = $properties | Where-Object { $_ -match '^\s*storeFile\s*=' } | Select-Object -First 1
        if ($storeEntry -notmatch '^\s*storeFile\s*=\s*fieldreport-shared\.jks\s*$') {
            throw 'key.properties storeFile must point to the verified original fieldreport-shared.jks.'
        }
    }
    $script:FlutterExe = Find-Flutter
    if (-not $script:FlutterExe) { throw 'Flutter not found. Set FLUTTER_ROOT or add flutter\bin to PATH.' }
    Trace "Flutter executable: $script:FlutterExe"
    $sdkCandidates = @($env:ANDROID_SDK_ROOT, $env:ANDROID_HOME, (Join-Path $env:LOCALAPPDATA 'Android\Sdk'), 'C:\Android\Sdk')
    foreach ($candidate in $sdkCandidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Container)) {
            $env:ANDROID_SDK_ROOT = $candidate
            $env:ANDROID_HOME = $candidate
            Trace "Android SDK: $candidate"
            break
        }
    }
    # Regression guard: an obsolete Cloud Run geocoding test previously blocked builds.
    $testFile = Join-Path $ProjectDir 'test\app_logic_test.dart'
    if ((Get-Content -LiteralPath $testFile -Raw) -match 'KakaoMapService\.buildAddressUri\s*\(') {
        throw 'Outdated Cloud Run map test detected; Kakao direct regression suite must run.'
    }
    # Fail closed if the latest bugfix files are missing or copied over by an old ZIP.
    foreach ($required in @('test\build135_regression_test.dart',
                             'test\build135_widget_regression_test.dart')) {
        if (-not (Test-Path -LiteralPath (Join-Path $ProjectDir $required) -PathType Leaf)) {
            throw "Missing BUILD140 regression test: $required. Extract a fresh BUILD140 ZIP."
        }
    }
    $mapSrc = Get-Content -LiteralPath (Join-Path $ProjectDir 'lib\kakao_map_service.dart') -Raw
    if ($mapSrc -notmatch 'dapi\.kakao\.com/v2/maps/sdk\.js' -or $mapSrc -notmatch 'TILES_PENDING') {
        throw 'Kakao direct map or tile-loading guard is missing. Build aborted.'
    }
    $workSrc = Get-Content -LiteralPath (Join-Path $ProjectDir 'lib\electrical\work_ui.dart') -Raw
    if ($workSrc -notmatch 'electricalWorkSpecsFor') {
        throw 'Electrical cable specification dropdown is missing. Build aborted.'
    }
    Invoke-Flutter 'Flutter version' @('--version')
    Invoke-Flutter 'Flutter doctor (environment report)' @('doctor','-v') $false
    Invoke-Flutter 'Resolve dependencies' @('pub','get')
    # Flutter analyze defaults to nonzero for warnings. Pre-existing lint warnings
    # are recorded but only analyzer ERRORs must block compilation.
    Invoke-Flutter 'Analyze (errors blocking, warnings reported)' @('analyze','--no-fatal-infos','--no-fatal-warnings')
    Invoke-Flutter 'Run ALL Flutter tests (blocking)' @('test','--no-pub')
    if (Test-Path -LiteralPath $ApkOutput -PathType Leaf) {
        Remove-Item -LiteralPath $ApkOutput -Force
    }
    if (Test-Path -LiteralPath $ExpectedOutput -PathType Leaf) {
        Remove-Item -LiteralPath $ExpectedOutput -Force
    }
    $buildMode = if ($Mode -eq 'TEST') { '--debug' } else { '--release' }
    Invoke-Flutter "Build $Mode APK" @('build','apk',$buildMode,'--no-pub')
    if (-not (Test-Path -LiteralPath $ExpectedOutput -PathType Leaf)) {
        throw "Flutter reported build success but APK missing: $ExpectedOutput"
    }
    $size = (Get-Item -LiteralPath $ExpectedOutput).Length
    if ($size -lt 1000000) { throw "APK looks too small ($size bytes). Build not accepted." }
    if ($Mode -eq 'FINAL') { Verify-Signature $ExpectedOutput }
    Copy-Item -LiteralPath $ExpectedOutput -Destination $ApkOutput -Force
    $sha = (Get-FileHash -LiteralPath $ApkOutput -Algorithm SHA256).Hash
    @('SUCCESS',"Mode: $Mode","APK: $ApkOutput","Bytes: $size","SHA256: $sha","Log: $Log") |
        Set-Content -LiteralPath $Result -Encoding UTF8
    Trace "SUCCESS: $ApkOutput"
    Trace "Size: $size bytes"
    Trace "SHA256: $sha"
    if ($Mode -eq 'TEST') {
        Trace 'Separate TEST app. This APK cannot update the existing release installation.'
    } else {
        Trace 'Signed FINAL APK. Test installation on a backup device before deploying.'
    }
    exit 0
} catch {
    $message = $_.Exception.Message
    @('FAILED',"Mode: $Mode","Step: $lastStep","Reason: $message","Log: $Log") |
        Set-Content -LiteralPath $Result -Encoding UTF8
    Trace "BUILD FAILED: $message"
    if (Test-Path -LiteralPath $Log) {
        Write-Host '==== Last 30 log lines ===='
        Get-Content -LiteralPath $Log -Tail 30 | ForEach-Object { Write-Host $_ }
    }
    exit 1
}
