$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
$env:Path = "$env:USERPROFILE\.cargo\bin;$env:Path"
if (!$env:ANDROID_HOME) { $env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk" }
if (!$env:ANDROID_NDK_HOME) { $env:ANDROID_NDK_HOME = "$env:ANDROID_HOME\ndk\30.0.16248370" }
rustup target add armv7-linux-androideabi i686-linux-android x86_64-linux-android aarch64-linux-android
if ($LASTEXITCODE) {throw "rustup failed"}
$env:RUSTFLAGS = '-C link-arg=-Wl,-z,max-page-size=16384'
cargo ndk -t arm64-v8a -t armeabi-v7a -t x86 -t x86_64 --platform 26 -o android-build/app/src/main/jniLibs build --release --lib --locked
if ($LASTEXITCODE) {throw "Rust Android build failed"}
$pythonExe = "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe"
if (!(Test-Path -LiteralPath $pythonExe)) { $pythonExe = 'python.exe' }
& $pythonExe prepare_android.py
if ($LASTEXITCODE) {throw "Android project generation failed"}
& .\android-build\gradlew.bat -p android-build :app:assembleDebug --no-configuration-cache --console=plain
if ($LASTEXITCODE) {throw "Gradle build failed"}
} finally {
    Pop-Location
}
