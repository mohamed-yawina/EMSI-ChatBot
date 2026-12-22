import 'dart:js_interop';

import 'package:web/web.dart' as web;

extension type _LoseContext(JSObject _) implements JSObject {
  external void loseContext();
}

bool hasWebGL2() {
  try {
    final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement;
    canvas.width = 1;
    canvas.height = 1;
    final gl = canvas.getContext('webgl2') as web.WebGL2RenderingContext?;
    if (gl == null) return false;
    final usable = !gl.isContextLost();
    final extension = gl.getExtension('WEBGL_lose_context');
    if (extension != null) _LoseContext(extension).loseContext();
    canvas.width = 0;
    canvas.height = 0;
    return usable;
  } catch (_) {
    return false;
  }
}
