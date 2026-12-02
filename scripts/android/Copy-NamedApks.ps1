[CmdletBinding()]
param(
    [string]$ProjectRoot,
    # 이 시각 이후에 만들어진 APK만 이름을 붙인다(예전 빌드에 새 버전 이름이 붙지 않게)
    [datetime]$Since = [datetime]::MinValue,
    [string]$AppName = "MuseArchive"
)

# Flutter가 만든 app-*.apk를 'MuseArchive-버전(-CPU).apk' 이름으로 같은 폴더에 복사한다.
# 원래 파일(app-release.apk 등)은 Flutter·설치 스크립트가 쓰므로 그대로 둔다.
# 예: app-release.apk → MuseArchive-1.1.0.apk, app-arm64-v8a-release.apk → MuseArchive-1.1.0-arm64-v8a.apk

$ErrorActionPreference = "Stop"

if (-not $ProjectRoot) {
    $ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
}
$ProjectRoot = [System.IO.Path]::GetFullPath($ProjectRoot)

$pubspec = Join-Path $ProjectRoot "pubspec.yaml"
$versionLine = Select-String -Path $pubspec -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)' | Select-Object -First 1
if (-not $versionLine) {
    throw "pubspec.yaml에서 version을 찾지 못했습니다: $pubspec"
}
$version = $versionLine.Matches[0].Groups[1].Value

$apkDir = Join-Path $ProjectRoot "build\app\outputs\flutter-apk"
if (-not (Test-Path $apkDir -PathType Container)) {
    throw "APK 폴더가 없습니다: $apkDir"
}

$copied = @()
foreach ($apk in Get-ChildItem -Path $apkDir -Filter "app-*release.apk" -File) {
    if ($apk.LastWriteTime -lt $Since) { continue }
    if ($apk.Name -notmatch '^app-(?:(?<abi>.+)-)?release\.apk$') { continue }
    $abi = $Matches['abi']
    $targetName = if ($abi) { "$AppName-$version-$abi.apk" } else { "$AppName-$version.apk" }
    $target = Join-Path $apkDir $targetName
    Copy-Item -LiteralPath $apk.FullName -Destination $target -Force
    $copied += $target
}

if ($copied.Count -eq 0) {
    Write-Host "이름을 붙일 새 APK가 없습니다(기준 시각: $Since)."
} else {
    Write-Host "프로젝트 이름으로 복사한 APK:"
    foreach ($path in $copied) { Write-Host "  $path" }
}
