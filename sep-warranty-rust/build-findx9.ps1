param([switch]$PrivateSync)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
$env:Path = "$env:USERPROFILE\.cargo\bin;$env:Path"
if (!$env:ANDROID_HOME) { $env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk" }
if (!$env:ANDROID_NDK_HOME) { $env:ANDROID_NDK_HOME = "$env:ANDROID_HOME\ndk\30.0.16248370" }
rustup target add aarch64-linux-android
if ($LASTEXITCODE) {throw "rustup failed"}
$env:CARGO_PROFILE_RELEASE_LTO = 'thin'
$env:RUSTFLAGS = '-C target-feature=+lse,+dotprod -C link-arg=-Wl,-z,max-page-size=16384'
cargo ndk -t arm64-v8a --platform 26 -o android-findx9/app/src/main/jniLibs build --release --lib --locked
if ($LASTEXITCODE) {throw "Rust Android build failed"}
$pythonExe = "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe"
if (!(Test-Path -LiteralPath $pythonExe)) { $pythonExe = 'python.exe' }
$opts = @('--findx9')
if ($PrivateSync) { $opts += '--private-sync' }
& $pythonExe prepare_android.py @opts
if ($LASTEXITCODE) {throw "Android project generation failed"}
& .\android-findx9\gradlew.bat -p android-findx9 :app:assembleRelease --no-configuration-cache --console=plain
if ($LASTEXITCODE) {throw "Gradle build failed"}
} finally {
    Pop-Location
}