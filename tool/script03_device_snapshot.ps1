param([Parameter(Mandatory=$true)][ValidatePattern('^[a-z0-9_-]+$')][string]$Label)
$ErrorActionPreference = 'Stop'
$workspace = Split-Path $PSScriptRoot -Parent
$output = Join-Path $workspace "docs\evidence\script03\device_$Label.txt"
if (Test-Path -LiteralPath $output) { throw "Snapshot already exists: $output" }
$serial = $env:ANDROID_SERIAL
if ([string]::IsNullOrWhiteSpace($serial)) { throw 'Set ANDROID_SERIAL to the physical device serial' }
$package = 'com.masroofi.masroofi_ai'
$devices = & adb devices -l
if (-not ($devices -match "^$([regex]::Escape($serial))\s+device\s")) { throw 'Required physical device unavailable' }
$lines = @("Read-only snapshot; device $serial; package $package", (Get-Date -Format o))
$files = & adb -s $serial shell run-as $package find files/masroofi -type f
if ($LASTEXITCODE -ne 0) { throw 'Ledger inventory unavailable' }
$files += @('files/models/arabic_asr/tiny-tokens.txt', 'files/models/arabic_asr/tiny-encoder.int8.onnx', 'files/models/arabic_asr/tiny-decoder.int8.onnx')
foreach ($file in $files) {
    $relative = $file.Trim()
    if ($relative -notmatch '^files/(masroofi|models/arabic_asr)/[A-Za-z0-9_./-]+$' -or $relative.Contains('..')) { throw 'Unexpected path' }
    $lines += & adb -s $serial shell run-as $package sha256sum $relative
    if ($LASTEXITCODE -ne 0) { throw "Hash failed: $relative" }
}
$lines += & adb -s $serial shell run-as $package ls -lR files/voice_temp
if ($LASTEXITCODE -ne 0) { throw 'Voice temp inventory unavailable' }
$lines += & adb -s $serial shell dumpsys package $package | Select-String 'versionCode=|versionName=|lastUpdateTime='
$lines | Set-Content -LiteralPath $output -Encoding utf8
Write-Output $output
