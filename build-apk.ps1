$ErrorActionPreference = "Stop"

$ProjectDir = $PSScriptRoot
$FlutterBin = if (Get-Command flutter -ErrorAction SilentlyContinue) {
  (Get-Command flutter).Source
} elseif (Test-Path "D:\Soft\flutter\bin\flutter.bat") {
  "D:\Soft\flutter\bin\flutter.bat"
} else {
  throw "Flutter SDK not found. Please add flutter to PATH."
}

# If the project path contains non-ASCII characters on Windows, use an ASCII junction for AOT gen_snapshot
$BuildDir = $ProjectDir
if ($ProjectDir -match "[^\x00-\x7F]") {
  $JunctionDir = "D:\Projects\baolive_mobile"
  if (-not (Test-Path $JunctionDir)) {
    New-Item -ItemType Directory -Force -Path "D:\Projects" | Out-Null
    cmd.exe /c mklink /J "$JunctionDir" "$ProjectDir" | Out-Null
  }
  $BuildDir = $JunctionDir
}

Set-Location $BuildDir
$env:USE_CN_MIRROR = "1"
$env:PUB_HOSTED_URL = "https://pub.flutter-io.cn"
$env:FLUTTER_STORAGE_BASE_URL = "https://storage.flutter-io.cn"
if (Test-Path "D:\Soft\android-sdk") {
  $env:ANDROID_HOME = "D:\Soft\android-sdk"
  $env:ANDROID_SDK_ROOT = "D:\Soft\android-sdk"
}
if (Test-Path "D:\Soft\pub-cache") { $env:PUB_CACHE = "D:\Soft\pub-cache" }
if (Test-Path "D:\Soft\.gradle") { $env:GRADLE_USER_HOME = "D:\Soft\.gradle" }

& $FlutterBin pub get
& $FlutterBin build apk --release --target-platform android-arm64 --split-per-abi

$Arm64Apk = Join-Path $ProjectDir "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
$ShortApk = Join-Path $ProjectDir "build\app\outputs\flutter-apk\baolive.apk"
if (Test-Path $Arm64Apk) {
  Copy-Item $Arm64Apk $ShortApk -Force
  Write-Host "`nAPK 输出位置: $ShortApk" -ForegroundColor Green
}
