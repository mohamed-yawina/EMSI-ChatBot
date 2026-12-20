import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'avatar_renderer.dart';

const avatarShellAsset = 'assets/avatar3d/shell.html';
const avatarShellUrl = 'file:///android_asset/flutter_assets/$avatarShellAsset';

AvatarRenderer? createRenderer(AvatarRenderPlatform platform) =>
    platform == AvatarRenderPlatform.android ? _AndroidAvatarRenderer() : null;

class _AndroidAvatarRenderer implements AvatarPreloadRenderer {
  final _ready = Completer<bool>();
  WebViewController? _controller;
  Future<void>? _setup;
  Future<void> _commands = Future<void>.value();
  VoidCallback? _onFailure;
  bool _disposed = false;
  bool _failed = false;

  void _failure() {
    if (_disposed || _failed) return;
    _failed = true;
    if (!_ready.isCompleted) _ready.complete(false);
    _onFailure?.call();
  }

  @override
  Future<bool> initialize({required VoidCallback onFailure}) async {
    _onFailure = onFailure;
    final controller = WebViewController(onPermissionRequest: (request) {
      unawaited(request.deny().catchError((Object _) {}));
    });
    _controller = controller;
    _setup = _configure(controller);
    await _setup;
    if (_disposed) return false;
    return await _ready.future;
  }

  Future<void> _configure(WebViewController controller) async {
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    if (_disposed) return;
    await controller.setBackgroundColor(const Color(0x00000000));
    if (_disposed) return;
    await controller.setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: (request) {
        if (_disposed && request.url == 'about:blank') return NavigationDecision.navigate;
        return request.isMainFrame && request.url == avatarShellUrl
            ? NavigationDecision.navigate : NavigationDecision.prevent;
      },
      onWebResourceError: (_) => _failure(),
    ));
    if (_disposed) return;
    await controller.addJavaScriptChannel('AvatarEvents', onMessageReceived: (message) {
      if (_disposed) return;
      if (message.message == 'ready' && !_ready.isCompleted) _ready.complete(true);
      if (message.message == 'failed') _failure();
    });
    if (_disposed) return;
    await controller.loadFlutterAsset(avatarShellAsset);
  }

  @override
  void update(AvatarAnimationState state) {
    final controller = _controller;
    if (_disposed || _failed || controller == null) return;
    final payload = jsonEncode(state.toJson());
    _commands = _commands.then((_) async {
      if (_disposed || _failed) return;
      await controller.runJavaScript('window.EMSIAndroidAvatar.update($payload)')
          .timeout(const Duration(seconds: 3));
    }).catchError((Object _) => _failure());
  }

  @override
  Widget buildView(BuildContext context) => IgnorePointer(child: WebViewWidget(controller: _controller!));

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _onFailure = null;
    if (!_ready.isCompleted) _ready.complete(false);
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(_cleanup(controller));
  }

  Future<void> _cleanup(WebViewController controller) async {
    try { await _setup?.timeout(const Duration(seconds: 3)); } catch (_) { /* Setup was interrupted. */ }
    try { await _commands.timeout(const Duration(seconds: 3)); } catch (_) { /* Pending update failed. */ }
    try { await controller.runJavaScript('window.EMSIAndroidAvatar?.dispose()').timeout(const Duration(seconds: 2)); } catch (_) { /* Page may have failed to load. */ }
    try { await controller.removeJavaScriptChannel('AvatarEvents'); } catch (_) { /* Channel may not exist. */ }
    try { await controller.loadRequest(Uri.parse('about:blank')); } catch (_) { /* Native view is closing. */ }
  }
}
