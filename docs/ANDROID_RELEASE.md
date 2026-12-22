# Android release readiness

This is a source and configuration audit. Android SDK installation, device connection, APK build and physical-device authentication remain deferred. The user subsequently reported 261 backend tests passed (one skipped), 117 Flutter tests passed, clean analysis and a successful Docker Web build. Those offline/Web results do not validate the Android release, which still requires a signed APK, an HTTPS staging endpoint and physical-device checks.

## Toolchain and packaging

The installed Flutter SDK metadata reports 3.47.6 with Dart 3.13.5, which matches the application's Dart constraint. The resolved defaults in its `FlutterExtension.kt` are compile/target SDK 36, minimum SDK 24 (Android 7.0), and NDK 28.2.13676358. The project declares AGP 9.1.0, Gradle wrapper 9.3.1, Kotlin 2.4.0 and Java/JVM 17. AGP and Gradle versions match the official compatibility table. The installed plugin manifests declare minimum SDK 23 for CameraX, 21 for BLE and STT, and 24 for TTS, NFC and Android image picking. Geolocator inherits the Flutter minimum. Compile SDK 36 meets the examined plugin declarations. Actual Gradle/plugin compatibility, installed Android SDK components, ABI packaging and generated manifests require the manual build. [AGP compatibility](https://developer.android.com/build/releases/about-agp), [JDK configuration](https://developer.android.com/build/jdks).

The package identifier remains `com.example.emsi_chatbot` and the manifest label is EMSI ChatBot. A unique organization-owned identifier and appropriate Play distribution configuration remain decisions before public publishing. Production contains the eight original PNG portraits. The former generic Three.js preview, unreferenced platform adapters and shell assets have been removed, along with the unused WebView dependency and its exclusive lock entries. Shared animation types and the independently tested renderer host remain. The next authorized `flutter pub get` refreshes generated plugin registrants and verifies the lock. The Web Dockerfile remains independent of Node or the generic renderer.

## USB development on a physical Android phone

Use a data-capable cable, enable Developer options and USB debugging on the authorized device, unlock it, and accept the computer's debugging authorization. Use the existing running backend on the PC's loopback port 8000 and leave Qdrant and API Compose bindings unchanged. `adb reverse` forwards the phone's loopback connection over USB, so LAN or public firewall exposure is unnecessary. The debug network configuration allows native cleartext only on loopback and the standard emulator alias. Dart-owned HTTP connections may implement their own policy, so use the documented loopback endpoint only for trusted local development. The release manifest prohibits cleartext and the Android release client independently requires an explicitly configured HTTPS API base. [USB reverse forwarding](https://developer.android.com/develop/ui/views/layout/webapps/access-local-server), [Flutter network policy](https://docs.flutter.dev/release/breaking-changes/network-policy-ios-android).

From the repository root in PowerShell, with the backend already running:

```powershell
Invoke-WebRequest http://127.0.0.1:8000/health -UseBasicParsing | Select-Object StatusCode
adb devices -l
$deviceSerial = Read-Host 'Authorized Android device serial'
adb -s $deviceSerial reverse tcp:8000 tcp:8000
adb -s $deviceSerial reverse --list
adb -s $deviceSerial shell am start -a android.intent.action.VIEW -d http://127.0.0.1:8000/health
```

On the phone, confirm that the browser displays the actual backend health response. If forwarding fails, check the USB authorization, selected device, backend readiness and port. Keep the reverse mapping active while using the debug app. The emulator's `10.0.2.2` alias does not address the PC from a physical device.

Build and install the debug APK only when ready for manual validation:

```powershell
Set-Location mobile
$supabaseUrl = Read-Host 'Supabase HTTPS project URL'
$publishableKey = Read-Host 'Supabase publishable client key'
flutter pub get
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8000 `
  --dart-define="SUPABASE_URL=$supabaseUrl" --dart-define="SUPABASE_PUBLISHABLE_KEY=$publishableKey"
adb -s $deviceSerial install -r build/app/outputs/flutter-apk/app-debug.apk
```

Use an existing authorized test account to sign in and send an authenticated classical question, then an agentic question only if the existing server rollout flag is deliberately enabled for the test. Confirm citations, image URLs, private signed attachments and history refer to the same backend and project. Confirm a refused request displays a safe error if reverse forwarding is removed. After the session:

```powershell
adb -s $deviceSerial reverse --remove tcp:8000
```

Do not add public port forwarding, expose Qdrant, disable TLS verification or include server credentials to make the phone work.

## Signed release APK

Use an approved HTTPS backend with a valid certificate, matching Supabase project, and existing server-side JWT verification and owner checks. `API_BASE_URL` must be an absolute HTTPS base without embedded credentials, query or fragment. The Android release client blocks startup on a missing or invalid base; the Web and debug configuration defaults remain available. Supabase requires the HTTPS project origin and a client publishable key. Add the exact `com.emsi.chatbot://login-callback/` callback to Supabase Auth redirect allowlists, and retain the Web HTTPS origin separately. Android routes the callback through the installed Supabase `app_links` handler and PKCE flow, with Flutter's competing default deep-link handler disabled. [Flutter plugin deep-link guidance](https://docs.flutter.dev/release/breaking-changes/deep-links-flag-change).

Release signing requires an authorized release keystore. Android's ignored `key.properties` file is read only for signing configuration. Keep the keystore outside version control and provide the following properties locally, using an absolute path with forward slashes:

```properties
storeFile=C:/private/path/to/approved-release.jks
storePassword=<private-store-password>
keyAlias=<approved-key-alias>
keyPassword=<private-key-password>
```

Without valid signing configuration the release is unsigned or the build fails. Debug signing is no longer used for release artifacts. Never publish an unsigned or debug-signed APK. The package identifier and signing ownership must be finalized before public distribution. Do not uninstall an installed APK to resolve a signature mismatch without approval, because uninstalling removes app-local session and settings.

From `mobile/`, after selecting the authorized release keystore and approved staging/production API:

```powershell
$apiUrl = Read-Host 'Approved HTTPS FastAPI base URL'
$supabaseUrl = Read-Host 'Supabase HTTPS project URL'
$publishableKey = Read-Host 'Supabase publishable client key'
flutter pub get
flutter build apk --release --dart-define="API_BASE_URL=$apiUrl" `
  --dart-define="SUPABASE_URL=$supabaseUrl" --dart-define="SUPABASE_PUBLISHABLE_KEY=$publishableKey"
```

The signed universal APK should be `build/app/outputs/flutter-apk/app-release.apk`. Verify its signature using the installed Android SDK Build Tools `apksigner verify --print-certs` and compare the public signer fingerprint with the authorized release certificate before installation. Use the same `adb -s $deviceSerial install -r build/app/outputs/flutter-apk/app-release.apk` command only if the package's existing signing identity permits an update. The production API must be reachable over HTTPS from the device independently of USB forwarding. Never put the Supabase service-role key, Groq key, bearer tokens, signing passwords or private URLs into Dart defines, logs or Git.

## Physical-device checks and limitations

| Area | Source audit and manual acceptance check |
| --- | --- |
| Authentication | Supabase initializes with PKCE and a publishable key. Check sign-in, cold/warm email confirmation and password-reset callbacks, token expiry, logout and two authorized users' isolated conversations/attachments. The SDK persists sessions in app-private preferences by default. Android backup is disabled; this is not an encrypted keystore-backed storage implementation. Verify production device-transfer/storage requirements before wider deployment. |
| Classical/agentic API | Use the real authenticated endpoint with the stable request ID, compare citations/refusals, upload responses and approval controls. Verify unauthorized/expired approval, disabled agentic mode, provider throttling and network loss. Check images load from the configured API origin and private storage URLs remain scoped. |
| Camera/gallery | Android CAMERA permission is declared with optional hardware feature flags. Real CameraX preview uses `enableAudio: false`, authorized capture/retake/confirm/cancel and controller disposal on background/session change. Gallery remains `image_picker`. Check denied/revoked permissions, front/back cameras where present, rotation and the 5 MiB upload limit. |
| French STT/TTS | RECORD_AUDIO and recognition/TTS service visibility are declared. Android requires installed/available speech recognition and French speech locale/voice; network needs are engine-dependent. Check editable transcription, denial, pause, cancellation, actual playback, continuous mode and no mic/TTS overlap. Bluetooth-microphone recognition is deliberately disabled by the existing STT option. Web requires compatible browser voice services. |
| GPS/map | Coarse/fine permission is requested only on explicit location action, with a 20-second bound. No background location permission or automatic storage. Check approximate/precise permission, disabled GPS, nearest verified campus and address directions. OSM tiles require network and reveal the requested map area to the tile provider. |
| BLE/NFC | Native Android Bluetooth scan/connect and legacy permissions are declared, NFC and BLE hardware optional. Real BLE scanning shows names/RSSI and stops after 15 seconds. NFC uses the reader only and stops after one tag/20 seconds. Check radio off, permission denial, tags, timeout, backgrounding and inert URI display. `neverForLocation` can restrict some beacon discovery; browser BLE chooser cannot supply native discovery RSSI. Compatible secure web browsers offer separate user-authorized GATT and Android Web NFC. |
| Personalized avatar | Native Flutter textured relief, precached original frames, continuous motion and playback cues, reduced motion, fullscreen and lifecycle suspension/cleanup remain active. Check background/resume, account change, interrupted speech, repeated screen open/close, thermal load and memory in the existing roadmap profiling procedure. No generic 3D assets or WebView are needed for the personalized version. |

Pending release blockers are a successful dependency/build resolution and signed artifact, an approved reachable HTTPS endpoint, physical Android hardware and authorized Supabase accounts. No actual live connectivity, APK or hardware results are recorded here.
