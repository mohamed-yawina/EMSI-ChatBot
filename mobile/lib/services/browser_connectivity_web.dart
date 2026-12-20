import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'browser_connectivity.dart';
import 'ndef_preview.dart';

BrowserHardwareDriver createBrowserHardwareDriver() => _WebHardwareDriver();

extension type _Bluetooth._(JSObject _) implements JSObject {
  external JSPromise<_BluetoothDevice> requestDevice(_BluetoothOptions options);
}

extension type _BluetoothOptions._(JSObject _) implements JSObject {
  external factory _BluetoothOptions({bool acceptAllDevices});
}

extension type _BluetoothDevice._(JSObject _) implements JSObject {
  external String? get name;
  external _GattServer? get gatt;
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _GattServer._(JSObject _) implements JSObject {
  external bool get connected;
  external JSPromise<_GattServer> connect();
  external void disconnect();
}

@JS('NDEFReader')
extension type _NdefReader._(JSObject _) implements JSObject {
  external factory _NdefReader();
  external JSPromise<JSAny?> scan(_NdefOptions options);
  external set onreading(JSFunction? callback);
  external set onreadingerror(JSFunction? callback);
}

extension type _NdefOptions._(JSObject _) implements JSObject {
  external factory _NdefOptions({web.AbortSignal signal});
}

extension type _NdefReadingEvent._(JSObject _) implements JSObject {
  external _NdefMessage get message;
}

extension type _NdefMessage._(JSObject _) implements JSObject {
  external JSArray<_NdefRecord> get records;
}

extension type _NdefRecord._(JSObject _) implements JSObject {
  external String get recordType;
  external String? get encoding;
  external JSDataView? get data;
}

BrowserHardwareException _failure(Object error) {
  if (error is BrowserHardwareException) return error;
  String? name;
  try { name = (error as JSObject).getProperty<JSString?>('name'.toJS)?.toDart; } catch (_) { /* No raw browser errors are exposed. */ }
  return BrowserHardwareException(switch (name) {
    'NotFoundError' || 'AbortError' => BrowserHardwareFailure.cancelled,
    'NotAllowedError' || 'SecurityError' => BrowserHardwareFailure.denied,
    'NotSupportedError' || 'NetworkError' => BrowserHardwareFailure.unavailable,
    'InvalidStateError' => BrowserHardwareFailure.busy,
    _ => BrowserHardwareFailure.failed,
  });
}

class _WebHardwareDriver implements BrowserHardwareDriver {
  // A browser chooser has no portable abort API. Never overlap outstanding
  // choosers, including when the original screen has already closed.
  static bool _chooserPending = false;
  _NdefReader? _reader;
  web.AbortController? _abort;
  Completer<List<String>>? _reading;

  _Bluetooth? get _bluetooth {
    try {
      final value = web.window.navigator.getProperty<JSObject?>('bluetooth'.toJS);
      return value != null && value['requestDevice'] != null ? _Bluetooth._(value) : null;
    } catch (_) { return null; }
  }

  @override
  BrowserHardwareCapabilities get capabilities {
    try {
      return BrowserHardwareCapabilities(secureContext: web.window.isSecureContext,
        bluetoothApi: _bluetooth != null, nfcApi: globalContext['NDEFReader'] != null);
    } catch (_) {
      return const BrowserHardwareCapabilities(secureContext: false, bluetoothApi: false, nfcApi: false);
    }
  }

  @override
  Future<BrowserBluetoothDevice> selectDevice() async {
    if (!capabilities.bluetooth) throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
    if (_chooserPending) throw const BrowserHardwareException(BrowserHardwareFailure.busy);
    _chooserPending = true;
    try {
      final device = await _bluetooth!.requestDevice(_BluetoothOptions(acceptAllDevices: true)).toDart;
      return _WebBluetoothDevice(device);
    } catch (error) {
      throw _failure(error);
    } finally {
      _chooserPending = false;
    }
  }

  @override
  Future<List<String>> readNdef() async {
    if (!capabilities.nfc) throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
    if (_reading != null) throw const BrowserHardwareException(BrowserHardwareFailure.busy);
    final result = Completer<List<String>>();
    _reading = result;
    void fail(Object error) {
      if (!result.isCompleted) result.completeError(_failure(error));
    }
    try {
      final reader = _reader = _NdefReader();
      final abort = _abort = web.AbortController();
      reader.onreading = ((_NdefReadingEvent event) {
        if (result.isCompleted || !identical(_reading, result)) return;
        try {
          final records = <String>[];
          for (final record in event.message.records.toDart.take(16)) {
            final data = record.data?.toDart;
            final length = data?.lengthInBytes ?? 0;
            final bytes = [for (var i = 0; i < length && i < 512; i++) data!.getUint8(i)];
            records.add(webNdefPreview(record.recordType, bytes, encoding: record.encoding, truncated: length > bytes.length));
          }
          result.complete(records);
        } catch (error) { fail(error); }
      }).toJS;
      reader.onreadingerror = ((web.Event _) => fail(const BrowserHardwareException(BrowserHardwareFailure.failed))).toJS;
      // scan is invoked during the original user gesture. The promise only
      // confirms scheduling; the first actual reading completes the result.
      unawaited(reader.scan(_NdefOptions(signal: abort.signal)).toDart.then<void>((_) {}, onError: (Object error) => fail(error)));
    } catch (error) { fail(error); }
    return result.future;
  }

  @override
  void cancelNdef() {
    final result = _reading;
    _reading = null;
    final reader = _reader;
    _reader = null;
    if (reader != null) {
      reader.onreading = null;
      reader.onreadingerror = null;
    }
    final abort = _abort;
    _abort = null;
    abort?.abort();
    if (result != null && !result.isCompleted) result.completeError(const BrowserHardwareException(BrowserHardwareFailure.cancelled));
  }
}

class _WebBluetoothDevice implements BrowserBluetoothDevice {
  _WebBluetoothDevice(this._device) {
    _listener = ((web.Event _) {
      _connectionRequested = false;
      if (!_events.isClosed) _events.add(null);
    }).toJS;
    _device.addEventListener('gattserverdisconnected', _listener);
  }
  final _BluetoothDevice _device;
  final _events = StreamController<void>.broadcast();
  late final JSFunction _listener;
  bool _disposed = false;
  bool _connectionRequested = false;
  static bool _connectionPending = false;

  @override
  String get name {
    final value = _device.name?.trim() ?? '';
    return value.isEmpty ? 'Appareil sans nom' : String.fromCharCodes(value.runes.take(100));
  }
  @override
  bool get canConnect => !_disposed && _device.gatt != null;
  @override
  bool get connected => !_disposed && _connectionRequested && (_device.gatt?.connected ?? false);
  @override
  Stream<void> get disconnected => _events.stream;

  @override
  Future<void> connect() async {
    if (!canConnect) throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
    if (_connectionPending) throw const BrowserHardwareException(BrowserHardwareFailure.busy);
    _connectionPending = true;
    _connectionRequested = true;
    try {
      final server = await _device.gatt!.connect().toDart;
      if (_disposed || !_connectionRequested) {
        server.disconnect();
        throw const BrowserHardwareException(BrowserHardwareFailure.cancelled);
      }
      if (!server.connected) throw const BrowserHardwareException(BrowserHardwareFailure.unavailable);
    } catch (error) { disconnect(); throw _failure(error); }
    finally { _connectionPending = false; }
  }

  @override
  void disconnect() {
    if (!_connectionRequested) return;
    _connectionRequested = false;
    try { _device.gatt?.disconnect(); } catch (_) { /* A disconnected radio may reject cleanup. */ }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try { _device.removeEventListener('gattserverdisconnected', _listener); }
    finally {
      disconnect();
      unawaited(_events.close());
    }
  }
}
