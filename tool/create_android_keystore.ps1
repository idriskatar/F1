# F1 Tracker Android release keystore uretimi (yalnizca yerel, CI'da calistirilmaz).
# Cikti: keystore dosyasi + GitHub Repository Secrets icin 4 deger.
# UYARI: Keysmart/anahtari kaybederseniz yayinlanan APK'leri ustune kuramazsiniz.
#        Bu dosyayi ve base64 degerini asla depoya/commit'e eklemeyin.

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $root 'android-release'
$jks = Join-Path $outDir 'f1-tracker-release.jks'
$props = Join-Path $outDir 'key.properties'
$envFile = Join-Path $outDir 'github-secrets.txt'

New-Item -ItemType Directory -Force -Path $outDir | Out-Null

if (Test-Path -LiteralPath $jks) {
    Write-Host "Mevcut keystore korundu: $jks"
    Write-Host "Yeni anahtar uretmek icin once bu dosyayi yedekleyip silin."
} else {
    $cmd = Get-Command keytool -ErrorAction SilentlyContinue
    $exe = if ($cmd) { $cmd.Source } else { '' }
    $patterns = @(
        "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe",
        "$env:LOCALAPPDATA\Programs\Android Studio\jbr\bin\keytool.exe",
        "$env:ProgramFiles\Java\jdk*\bin\keytool.exe",
        "$env:ProgramFiles\Eclipse Adoptium\jdk*\bin\keytool.exe"
    )
    if (-not $exe) {
        foreach ($pattern in $patterns) {
            $found = Get-ChildItem -Path $pattern -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) { $exe = $found.FullName; break }
        }
    }
    if (-not $exe) { throw 'keytool bulunamadi. JDK 17+ kurun veya JAVA_HOME ayarlayin.' }

    $storePass = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 24 | ForEach-Object { [char]$_ })
    $keyPass = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 24 | ForEach-Object { [char]$_ })

    & $exe -genkeypair -v `
        -keystore $jks `
        -keyalg RSA -keysize 2048 -validity 10000 `
        -alias f1_tracker_release `
        -storepass $storePass -keypass $keyPass `
        -dname "CN=F1 Tracker, OU=Personal, O=Idris Katar, L=Istanbul, S=Istanbul, C=TR"

    @"
storePassword=$storePass
keyPassword=$keyPass
storeFile=$jks
keyAlias=f1_tracker_release
"@ | Set-Content -LiteralPath $props -Encoding utf8

    $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($jks))
    @"
ANDROID_KEYSTORE_BASE64=$b64
ANDROID_KEYSTORE_PASSWORD=$storePass
ANDROID_KEY_ALIAS=f1_tracker_release
ANDROID_KEY_PASSWORD=$keyPass
"@ | Set-Content -LiteralPath $envFile -Encoding ascii
}

Write-Host ""
Write-Host "Keystore : $jks"
Write-Host "Secret degerleri: $envFile"
Write-Host "Bu 4 satiri GitHub > Settings > Secrets and variables > Actions > New repository secret olarak ekleyin."
Write-Host "Sonra android-release/ klasorunu GIT'E EKLEMEYIN (.gitignore'da)."
