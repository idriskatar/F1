# Android imzalama ve kaldırmadan güncelleme

## Neden gerekli?

`release.yml` daha önce APK'yi Flutter'ın **debug keystore'u** ile üretiyordu. Bu iki soruna yol açar:

1. Her GitHub runner'da debug keystore farklı olabilir → aynı cihazdaki eski APK ile imza uyuşmaz.
2. `pubspec.yaml` `1.8.0+1` olduğu için Android `versionCode` her sürümde **1** kalıyordu → aynı imzayla bile "üstüne kurulum" reddedilir.

Şimdi her Release:

- depoya girmeyen kalıcı bir release keystore ile imzalanır,
- `versionCode` olarak `github.run_number` kullanır (her koşuda artar),
- `apksigner verify` ile imzayı doğrular.

## Tek seferlik kurulum (siz)

1. PowerShell'de proje kökünden:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tool\create_android_keystore.ps1
   ```

   Betik `android-release/f1-tracker-release.jks` dosyasını ve `android-release/github-secrets.txt` içinde 4 satır üretir. **Bu klasörü GitHub'a göndermeyin** (`.gitignore`'da).

2. GitHub → repo → **Settings → Secrets and variables → Actions → New repository secret** ile şu 4 secret'i ekleyin:

   | Secret | Değer |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | `github-secrets.txt` içindeki base64 satırı |
   | `ANDROID_KEYSTORE_PASSWORD` | store şifresi |
   | `ANDROID_KEY_ALIAS` | `f1_tracker_release` |
   | `ANDROID_KEY_PASSWORD` | key şifresi |

3. Bir sonraki `v*` tag push'unda Android job'u keystore'u `$RUNNER_TEMP` içine açar, `android/key.properties` yazar, `build.gradle` içine release signing config ekler, APK'yi imzalar ve doğrular.

## Anahtarı kaybederseniz

Yayınlanan APK'lerin üstüne **yeni bir anahtarla kurulum yapılamaz**; kullanıcılar uygulamayı kaldırıp yeniden kurmak zorunda kalır. `android-release/` klasörünü (özellikle `.jks` ve `key.properties`) güvenli bir yerde yedekleyin.

## Mevcut kurulumlar

- Cihazınızda bulunan v1.8.0 ve öncesi APK'ler debug anahtarıyla imzalıysa, yeni kalıcı anahtarlı sürüm ilk kez kurulurken Android **"uygulama kaldırılıp yeniden kurulmalı"** diyebilir. Bu bir kez gereklidir.
- Aynı kalıcı anahtarla yayınlanan sonraki sürümler **kaldırmadan üstüne kurulur**; uygulama verileri (SQLite önbellek, tema tercihi, replay önbelleği) korunur.

## Kontrol

Release koşusundaki Android job logunda şunu arayın:

```
APK signed with f1_tracker_release and verified.
```

`apksigner verify --print-certs` çıktısında sertifika sahibi `CN=F1 Tracker, OU=Personal, O=Idris Katar, ...` görünmeli.

## Paket adı

Uygulama kimliği `com.idriskatar.f1_tracker` sabittir. Değiştirilirse mevcut kurulum "başka bir uygulama" sayılır ve üstüne kurulum bozulur.
