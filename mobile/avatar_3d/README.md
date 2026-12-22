# Retired generic avatar prototype

The Android release audit removed the unused generic Three.js character, Web and Android adapters, packaging scripts, generated shell and bridge assets, and the exclusive WebView dependency. The production avatar is the original personalized human portrait rendered by Flutter. Shared animation state and the tested renderer host remain in `mobile/lib/widgets/avatar_renderer.dart`. Ignored local Node caches can remain on disk and are excluded from Docker; they are not part of the application.

See [Android release readiness](../../docs/ANDROID_RELEASE.md) for current build and validation instructions.
