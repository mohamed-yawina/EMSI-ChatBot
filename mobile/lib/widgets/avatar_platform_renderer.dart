import 'avatar_renderer.dart';
import 'avatar_platform_renderer_android.dart'
    if (dart.library.js_interop) 'avatar_platform_renderer_web.dart' as platform;

AvatarRenderer? createPlatformAvatarRenderer(AvatarRenderPlatform supported) => platform.createRenderer(supported);
