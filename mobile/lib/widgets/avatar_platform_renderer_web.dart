import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'avatar_renderer.dart';

const _viewType = 'emsi-local-3d-avatar';
final _views = <int, web.HTMLDivElement>{};
int _nextView = 0;
bool _registered = false;
Future<void>? _loadingBridge;

@JS('EMSIAvatar')
external _AvatarBridge? get _bridge;

extension type _AvatarBridge(JSObject _) implements JSObject {
  external _Scene createAvatarScene(web.HTMLDivElement container, _SceneOptions options);
}

extension type _SceneOptions._(JSObject _) implements JSObject {
  external factory _SceneOptions({JSFunction onFailure});
}

extension type _Scene(JSObject _) implements JSObject {
  external void update(JSObject state);
  external void dispose();
}

AvatarRenderer? createRenderer(AvatarRenderPlatform platform) =>
    platform == AvatarRenderPlatform.webGL2 ? _WebAvatarRenderer() : null;

Future<void> _loadBridge() async {
  if (_bridge != null) return;
  if (_loadingBridge != null) {
    await _loadingBridge;
    return;
  }
  final ready = Completer<void>();
  final script = web.document.createElement('script') as web.HTMLScriptElement;
  final url = Uri.parse(web.document.baseURI).resolve(ui_web.assetManager.getAssetUrl('assets/avatar3d/bridge.js'));
  if (url.origin != Uri.base.origin) throw StateError('Avatar bundle must be local to the application');
  script.src = url.toString();
  script.onload = ((web.Event _) {
    if (!ready.isCompleted) ready.complete();
  }).toJS;
  script.onerror = ((web.Event _) {
    if (!ready.isCompleted) ready.completeError(StateError('Avatar bundle unavailable'));
  }).toJS;
  final loading = ready.future.timeout(const Duration(seconds: 5));
  _loadingBridge = loading;
  try {
    try {
      web.document.head!.appendChild(script);
    } catch (error) {
      if (!ready.isCompleted) ready.completeError(error);
    }
    await loading;
    if (_bridge == null) throw StateError('Avatar bridge unavailable');
  } finally {
    script.onload = null;
    script.onerror = null;
    script.remove();
    _loadingBridge = null;
  }
}

class _WebAvatarRenderer implements AvatarRenderer {
  final int _id = _nextView++;
  _Scene? _scene;
  bool _disposed = false;

  @override
  Future<bool> initialize({required VoidCallback onFailure}) async {
    await _loadBridge();
    if (_disposed) return false;
    if (!_registered) {
      _registered = ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId, {Object? params}) {
        return _views[params] ?? web.document.createElement('div');
      });
      if (!_registered) return false;
    }
    final container = web.document.createElement('div') as web.HTMLDivElement;
    container.style
      ..setProperty('width', '100%')
      ..setProperty('height', '100%')
      ..setProperty('pointer-events', 'none');
    container.setAttribute('aria-hidden', 'true');
    _views[_id] = container;
    // A detached canvas can initialize at 1px; its ResizeObserver resizes it
    // after the platform view is mounted. No per-session factory registration.
    _scene = _bridge!.createAvatarScene(container, _SceneOptions(onFailure: (() {
      if (!_disposed) onFailure();
    }).toJS));
    return true;
  }

  @override
  void update(AvatarAnimationState state) {
    if (!_disposed) _scene?.update(state.toJson().jsify() as JSObject);
  }

  @override
  Widget buildView(BuildContext context) => HtmlElementView(
    key: ValueKey(_id), viewType: _viewType, creationParams: _id,
  );

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      _scene?.dispose();
    } finally {
      _scene = null;
      _views.remove(_id);
    }
  }
}
