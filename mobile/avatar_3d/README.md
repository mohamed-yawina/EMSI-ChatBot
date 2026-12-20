# Procedural 3D avatar prototype

This is a development-only Three.js prototype. Production EMSI ChatBot uses the personalized V4.5 human portrait exclusively; the generic character and renderer selectors are absent from the user-facing application. The prototype and platform adapter source are retained for future explicitly approved identity-matched assets. Its assets are excluded from production Flutter and Docker packaging. The standalone preview demonstrates five animation phases without using authentication, microphone or RAG.

## Local packaging and validation commands

From the repository root in PowerShell, run the approved installation and packaging manually:

```powershell
Set-Location mobile/avatar_3d
npm install
npm run build
npm test
Set-Location ..
flutter pub get
flutter analyze
flutter test
```

The build generates `dist/preview.js`, `mobile/assets/avatar3d/bridge.js` and the Three.js license beside the dormant adapter shell. Review both generated lockfiles; subsequently use `npm ci` instead of `npm install`. No CDN/runtime network API is used. These files are not included in production Flutter assets. None of these commands were executed during the personalized-avatar update.

For Flutter Web, from `mobile` use the actual local Supabase publishable configuration:

```powershell
flutter run -d chrome --web-port 5000 `
  --dart-define=API_BASE_URL=http://127.0.0.1:8000 `
  --dart-define=SUPABASE_URL=https://your-project-ref.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_your_project_key
```

For an Android emulator with the same local backend:

```powershell
flutter devices
flutter run -d emulator-5554 `
  --dart-define=API_BASE_URL=http://10.0.2.2:8000 `
  --dart-define=SUPABASE_URL=https://your-project-ref.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_your_project_key
```

Substitute the displayed device ID and actual reachable backend URL for a physical phone. Verify the personalized portrait in all five real voice states, fullscreen, reduced motion, background/resume, and missing-expression fallback. Inspect GPU usage and verify that voice controls and citations remain accessible.

For Docker from the repository root:

```powershell
docker compose build flutter_web
docker compose up -d --no-deps flutter_web
```

The frontend Dockerfile builds the personalized Flutter avatar without the generic prototype or Node stage. No backend rebuild or volume change is required.

## Platform integration

- Web: the conditional adapter loads the same-origin Flutter asset, registers one `HtmlElementView` factory, mounts the bounded canvas and forwards only phase, activity, reduced motion and virtual camera values. It checks WebGL2 and disposes the session on failure or exit.
- Android: `webview_flutter` loads the local `assets/avatar3d/shell.html` using the bundled script. The channel accepts only readiness/failure; navigation is confined to the shell, permission requests are denied, and the shell has a restricted content security policy. A preload surface preserves the WebView through its readiness handshake. Flutter owns all chat and hardware controls. API 24 and device WebGL2 remain the prerequisites.
- The same host preserves the selected renderer through fullscreen and falls back to V4.5 on unsupported capabilities, initialization failure, timeout, reduced motion or context loss. Only generated bundle, license and local shell are included as Flutter assets. No authentication or conversation data crosses the JavaScript bridge.

For future replacement, the scene exposes `replaceModel(arrayBuffer, clipNames)`. It preflights a self-contained GLB 2.0 (20 MiB maximum, no external buffers or images), requires named clips for all five states, normalizes model height and retains a working procedural scene on rejected input. A licensed model and verified clip mappings are still required. Mouth movement is generic playback activity, with no phoneme synchronization.
