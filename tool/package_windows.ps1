#Requires -Version 5.1
# 在 Windows 10/11 x64 上打包 MhxyHelper：
#   1. 调用 flutter build windows --release（需要 Flutter 3.38+ 与 Visual Studio 2022
#      「使用 C++ 的桌面开发」工作负载 + Windows 10/11 SDK）；
#   2. 把 build\windows\x64\runner\Release 的产物复制到 dist\MhxyHelper-Windows-x64；
#   3. 写入使用说明并压缩为 dist\MhxyHelper-Windows-x64.zip。
#
# 用法：FLUTTER_BIN=C:\path\to\flutter.bat .\tool\package_windows.ps1
#   flutter 在 PATH 中时可省略 FLUTTER_BIN。
param(
  [string]$FlutterBin = $env:FLUTTER_BIN
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$appName = "MhxyHelper"
$stageName = "MhxyHelper-Windows-x64"

function Find-VcRuntimeDirectory {
  $candidates = @()
  $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
  if (Test-Path $vswhere) {
    $installations = & $vswhere -all -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($installations) { $candidates += $installations }
  }
  $candidates += @(
    (Join-Path $env:ProgramFiles "Microsoft Visual Studio\2022\Community"),
    (Join-Path $env:ProgramFiles "Microsoft Visual Studio\2022\Professional"),
    (Join-Path $env:ProgramFiles "Microsoft Visual Studio\2022\Enterprise"),
    (Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\2022\BuildTools")
  )
  foreach ($root in ($candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique)) {
    $redistRoot = Join-Path $root "VC\Redist\MSVC"
    if (-not (Test-Path $redistRoot)) { continue }
    $crtDirs = Get-ChildItem -Path $redistRoot -Directory |
      ForEach-Object { Join-Path $_.FullName "x64\Microsoft.VC143.CRT" } |
      Where-Object { Test-Path (Join-Path $_ "vcruntime140_1.dll") } |
      Sort-Object -Descending
    if ($crtDirs) { return ($crtDirs | Select-Object -First 1) }
  }
  return $null
}

if (-not $FlutterBin) {
  $cmd = Get-Command flutter -ErrorAction SilentlyContinue
  if ($cmd) { $FlutterBin = $cmd.Source }
}
if (-not $FlutterBin -or -not (Test-Path $FlutterBin)) {
  Write-Error "找不到 flutter，请通过 FLUTTER_BIN 环境变量或 -FlutterBin 参数指定 flutter.bat 路径"
  exit 1
}

Write-Host "==> 1/3 flutter build windows --release"
Push-Location $root
$previousErrorActionPreference = $ErrorActionPreference
try {
  $buildLog = Join-Path $root "build\windows-build.log"
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $buildLog) | Out-Null

  # Flutter / CMake / MSBuild commonly write progress and warnings to stderr.
  # Let the native exit code decide failure so stderr output does not abort PowerShell.
  $ErrorActionPreference = 'Continue'
  & $FlutterBin build windows --release *>&1 | Tee-Object -FilePath $buildLog
  $buildExitCode = $LASTEXITCODE
  $ErrorActionPreference = $previousErrorActionPreference

  if ($buildExitCode -ne 0) {
    $tail = (Get-Content -Path $buildLog -Tail 160 -ErrorAction SilentlyContinue) -join "`n"
    if (-not $tail) {
      $tail = 'No build output was captured.'
    }
    Write-Output "::error::Windows build failed (exit code $buildExitCode): $([Uri]::EscapeDataString($tail))"
    throw "flutter build windows 失败（退出码 $buildExitCode）"
  }
} finally {
  $ErrorActionPreference = $previousErrorActionPreference
  Pop-Location
}

Write-Host "==> 2/3 收集构建产物"
$candidates = @(
  (Join-Path $root "build\windows\x64\runner\Release"),
  (Join-Path $root "build\windows\x64\runner\release"),
  (Join-Path $root "build\windows\runner\Release")
)
$releaseDir = $candidates |
  Where-Object { Test-Path (Join-Path $_ "$appName.exe") } |
  Select-Object -First 1
if (-not $releaseDir) {
  $found = Get-ChildItem (Join-Path $root "build\windows") -Recurse -Filter "$appName.exe" -File -ErrorAction SilentlyContinue |
    Select-Object -First 1
  if ($found) { $releaseDir = $found.Directory.FullName }
}
if (-not $releaseDir) {
  throw "找不到构建产物 $appName.exe，请确认 flutter build windows 已成功完成"
}
foreach ($required in @("${appName}.exe", "flutter_windows.dll", "data")) {
  if (-not (Test-Path (Join-Path $releaseDir $required))) {
    throw "构建产物缺少 $required：$releaseDir"
  }
}

$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$stage = Join-Path $dist $stageName
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force -Path $stage | Out-Null
Copy-Item -Path (Join-Path $releaseDir "*") -Destination $stage -Recurse -Force

# Ship the MSVC runtime DLLs next to the executable so the app starts on
# Windows machines without the Visual C++ Redistributable installed.
$crtDir = Find-VcRuntimeDirectory
if (-not $crtDir) {
  throw "找不到 Microsoft.VC143.CRT 运行库目录，无法随包附带 VCRUNTIME140_1.dll"
}
Copy-Item -Path (Join-Path $crtDir "*.dll") -Destination $stage -Force

$notes = @"
MhxyHelper Windows 版使用说明
============================

运行环境
- Windows 10（建议 1903 及以上）或 Windows 11，64 位。
- 程序已内置 MSVC 运行库，无需额外安装 Visual C++ Redistributable。

功能说明
- 五开夜叉记录册：记录梦魇夜叉奖励（收益按 ×5 展示），支持三黄至五黄特效、
  收益对比、日报 / 周报与小窗模式。
- 小工具合集：五色灵尘、星辉石、宝石、奇经八脉、副本日常攻略、跑环记账。
"@
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText((Join-Path $stage "使用说明.txt"), $notes, $utf8NoBom)

Write-Host "==> 3/3 压缩 zip"
$zip = Join-Path $dist "$stageName.zip"
if (Test-Path $zip) { Remove-Item -Force $zip }
Compress-Archive -Path $stage -DestinationPath $zip -CompressionLevel Optimal

Write-Host "完成："
Write-Host "  $stage"
Write-Host "  $zip"
