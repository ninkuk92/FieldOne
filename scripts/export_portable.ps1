param(
    [Parameter(Mandatory = $true)]
    [string]$Root,
    [Parameter(Mandatory = $true)]
    [string]$Output
)

$ErrorActionPreference = 'Stop'
$rootPath = (Resolve-Path -LiteralPath $Root).Path
$skipDirectories = @('build', '.dart_tool', '.gradle-user-home', '.git', '.idea', '.vscode')
$stage = Join-Path $env:TEMP 'FieldReportApp_BUILD90_PORTABLE_STAGE'

if (Test-Path -LiteralPath $stage) {
    Remove-Item -LiteralPath $stage -Recurse -Force
}
New-Item -ItemType Directory -Path $stage | Out-Null

try {
    $files = Get-ChildItem -LiteralPath $rootPath -Recurse -File | Where-Object {
        $relative = $_.FullName.Substring($rootPath.Length + 1)
        $top = ($relative -split '[\\/]')[0]
        ($skipDirectories -notcontains $top) -and ($_.FullName -ne $Output)
    }

    foreach ($file in $files) {
        $relative = $file.FullName.Substring($rootPath.Length + 1)
        $destination = Join-Path $stage $relative
        $destinationDirectory = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $destinationDirectory)) {
            New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null
        }
        Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
    }

    if (Test-Path -LiteralPath $Output) {
        Remove-Item -LiteralPath $Output -Force
    }
    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $Output -CompressionLevel Optimal -Force
}
finally {
    if (Test-Path -LiteralPath $stage) {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
