import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'avatar_web_capability_stub.dart'
    if (dart.library.js_interop) 'avatar_web_capability.dart' as browser;

enum VoiceAvatarPhase { idle, listening, thinking, speaking, error }

enum AvatarRenderPlatform { webGL2, android }

enum AvatarRendererStatus { portrait, loading, ready, unavailable }

@immutable
class AvatarCameraPose {
  const AvatarCameraPose({this.yaw = 0, this.pitch = 0, this.zoom = 1});
  final double yaw;
  final double pitch;
  final double zoom;
}

@immutable
class AvatarAnimationState {
  const AvatarAnimationState({required this.phase, required this.active, required this.reducedMotion, this.camera = const AvatarCameraPose()});
  final VoiceAvatarPhase phase;
  final bool active;
  final bool reducedMotion;
  final AvatarCameraPose camera;

  Map<String, Object> toJson() => {
    'phase': phase.name, 'active': active, 'reducedMotion': reducedMotion,
    'camera': {'yaw': camera.yaw.clamp(-0.8, 0.8), 'pitch': camera.pitch.clamp(-0.35, 0.35), 'zoom': camera.zoom.clamp(0.75, 1.4)},
  };
}

/// Optional renderer session. Implementations own their model, render loop,
/// native surface and resources. Initialization must leave animation paused
/// until an active update arrives. Dispose must abort unfinished initialization
/// and be safe before initialization finishes. Failure includes context loss.
/// Only animation state is supplied; no conversation or authentication data.
abstract interface class AvatarRenderer {
  Future<bool> initialize({required VoidCallback onFailure});
  void update(AvatarAnimationState state);
  Widget buildView(BuildContext context);
  void dispose();
}

/// Native views that need a mounted surface before their readiness handshake.
/// buildView must be available immediately after initialize has been called.
abstract interface class AvatarPreloadRenderer implements AvatarRenderer {}

typedef AvatarRendererFactory = AvatarRenderer? Function(AvatarRenderPlatform platform);
typedef AvatarCapabilityProbe = Future<AvatarRenderPlatform?> Function();

Future<AvatarRenderPlatform?> detectAvatarPlatform() async {
  if (kIsWeb) {
    return browser.hasWebGL2() ? AvatarRenderPlatform.webGL2 : null;
  }
  // An Android adapter still has to verify its own graphics/WebView support.
  return defaultTargetPlatform == TargetPlatform.android ? AvatarRenderPlatform.android : null;
}

/// Mounts the approved optional renderer only after capability and readiness
/// checks. The portrait remains available while loading or after any failure.
class AvatarRendererHost extends StatefulWidget {
  const AvatarRendererHost({
    super.key, required this.phase, required this.fallback,
    this.factory, this.probe = detectAvatarPlatform, this.camera = const AvatarCameraPose(), this.onStatus,
  });
  final VoiceAvatarPhase phase;
  final Widget fallback;
  final AvatarRendererFactory? factory;
  final AvatarCapabilityProbe probe;
  final AvatarCameraPose camera;
  final ValueChanged<AvatarRendererStatus>? onStatus;

  @override
  State<AvatarRendererHost> createState() => _AvatarRendererHostState();
}

class _AvatarRendererHostState extends State<AvatarRendererHost> with WidgetsBindingObserver {
  final _fallbackKey = GlobalKey();
  AvatarRenderer? _renderer;
  int _generation = 0;
  bool _ready = false;
  bool _configured = false;
  bool _reducedMotion = false;
  bool _tickerEnabled = true;
  bool _foreground = true;

  AvatarAnimationState get _animation => AvatarAnimationState(
    phase: widget.phase, active: _foreground && _tickerEnabled, reducedMotion: _reducedMotion, camera: widget.camera,
  );

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    final changed = !_configured || reduced != _reducedMotion;
    _reducedMotion = reduced;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _configured = true;
    if (changed) {
      _restart();
    } else {
      _update();
    }
  }

  @override
  void didUpdateWidget(covariant AvatarRendererHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.factory != widget.factory || oldWidget.probe != widget.probe) {
      _restart();
    } else if (oldWidget.phase != widget.phase || oldWidget.camera != widget.camera) {
      _update();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _update();
  }

  void _restart() {
    final generation = ++_generation;
    _release();
    final factory = widget.factory;
    // Do not allocate a graphics context or initialize an engine without an
    // explicitly provided adapter. Reduced motion uses the static portrait.
    if (factory == null || _reducedMotion) {
      _notify(AvatarRendererStatus.portrait);
      return;
    }
    _notify(AvatarRendererStatus.loading);
    unawaited(_initialize(factory, generation));
  }

  Future<void> _initialize(AvatarRendererFactory factory, int generation) async {
    try {
      final platform = await widget.probe().timeout(const Duration(seconds: 3));
      if (!mounted || generation != _generation) return;
      if (platform == null) {
        _fail(generation);
        return;
      }
      final renderer = factory(platform);
      if (renderer == null) {
        _fail(generation);
        return;
      }
      _renderer = renderer;
      final readiness = renderer.initialize(onFailure: () => _scheduleFailure(generation));
      if (renderer is AvatarPreloadRenderer) setState(() {});
      final ready = await readiness
          .timeout(const Duration(seconds: 8));
      if (!mounted || generation != _generation) return;
      if (!ready) {
        _fail(generation);
        return;
      }
      renderer.update(_animation);
      setState(() => _ready = true);
      _notify(AvatarRendererStatus.ready);
    } catch (_) {
      _fail(generation);
    }
  }

  void _update() {
    if (!_ready) return;
    try {
      _renderer?.update(_animation);
    } catch (_) {
      _scheduleFailure(_generation);
    }
  }

  void _scheduleFailure(int generation) => scheduleMicrotask(() => _fail(generation));

  void _fail(int generation) {
    if (!mounted || generation != _generation) return;
    _generation++;
    setState(_release);
    _notify(AvatarRendererStatus.unavailable);
  }

  void _notify(AvatarRendererStatus status) {
    if (widget.onStatus == null) return;
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) widget.onStatus?.call(status);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _release() {
    final renderer = _renderer;
    _renderer = null;
    _ready = false;
    try {
      renderer?.dispose();
    } catch (_) {
      // Adapter cleanup must never prevent the portrait from being displayed.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = KeyedSubtree(key: _fallbackKey, child: widget.fallback);
    final renderer = _renderer;
    if (renderer is AvatarPreloadRenderer) {
      try {
        // Preserve the mounted native surface through its readiness handshake.
        return Stack(fit: StackFit.expand, children: [
          IgnorePointer(child: Opacity(opacity: _ready ? 1 : 0, child: ExcludeSemantics(child: renderer.buildView(context)))),
          if (!_ready) fallback,
        ]);
      } catch (_) {
        _scheduleFailure(_generation);
        return fallback;
      }
    }
    if (_ready) {
      try {
        return ExcludeSemantics(child: _renderer!.buildView(context));
      } catch (_) {
        _scheduleFailure(_generation);
      }
    }
    return fallback;
  }
}
