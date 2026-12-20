import 'dart:async';

import 'package:flutter/foundation.dart';

import 'browser_connectivity_stub.dart'
    if (dart.library.js_interop) 'browser_connectivity_web.dart' as platform;

enum BrowserHardwareFailure { unsupported, cancelled, busy, denied, unavailable, timeout, failed }

class BrowserHardwareException implements Exception {
  const BrowserHardwareException(this.failure);
  final BrowserHardwareFailure failure;
}

class BrowserHardwareCapabilities {
  const BrowserHardwareCapabilities({required this.secureContext, required this.bluetoothApi, required this.nfcApi});
  final bool secureContext, bluetoothApi, nfcApi;
  bool get bluetooth => secureContext && bluetoothApi;
  bool get nfc => secureContext && nfcApi;
}

abstract interface class BrowserBluetoothDevice {
  String get name;
  bool get canConnect;
  bool get connected;
  Stream<void> get disconnected;
  Future<void> connect();
  void disconnect();
  void dispose();
}

abstract interface class BrowserHardwareDriver {
  BrowserHardwareCapabilities get capabilities;
  Future<BrowserBluetoothDevice> selectDevice();
  Future<List<String>> readNdef();
  void cancelNdef();
}

/// Owns one explicitly selected browser device and one read-only NFC session.
/// Operation generations discard late browser results after timeout or cancel.
class BrowserConnectivity extends ChangeNotifier {
  BrowserConnectivity({BrowserHardwareDriver? driver, this.bleTimeout = const Duration(seconds: 30),
    this.nfcTimeout = const Duration(seconds: 20)}) : _driver = driver ?? platform.createBrowserHardwareDriver();

  final BrowserHardwareDriver _driver;
  final Duration bleTimeout, nfcTimeout;
  BrowserBluetoothDevice? _device;
  StreamSubscription<void>? _disconnectEvents;
  int _bleRun = 0, _nfcRun = 0;
  bool _disposed = false, _blePending = false, _nfcPending = false;

  BrowserHardwareCapabilities get capabilities => _driver.capabilities;
  String? get selectedName => _device?.name;
  bool get canConnect => _device?.canConnect ?? false;
  bool get connected => _device?.connected ?? false;

  void _changed() { if (!_disposed) notifyListeners(); }

  void _forgetDevice() {
    unawaited(_disconnectEvents?.cancel());
    _disconnectEvents = null;
    final device = _device;
    _device = null;
    device?.dispose();
  }

  Future<void> selectDevice() async {
    if (_disposed || !capabilities.bluetooth) throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
    if (_blePending) throw const BrowserHardwareException(BrowserHardwareFailure.busy);
    final run = ++_bleRun;
    _forgetDevice();
    _blePending = true;
    try {
      // Invoke synchronously from the user's button handler, before any await.
      final pending = _driver.selectDevice().then((device) {
        if (_disposed || run != _bleRun) {
          device.dispose();
          throw const BrowserHardwareException(BrowserHardwareFailure.cancelled);
        }
        return device;
      });
      final selected = await pending.timeout(bleTimeout);
      if (_disposed || run != _bleRun) {
        selected.dispose();
        throw const BrowserHardwareException(BrowserHardwareFailure.cancelled);
      }
      _device = selected;
      _disconnectEvents = selected.disconnected.listen((_) => _changed());
      _changed();
    } on TimeoutException {
      if (run == _bleRun) ++_bleRun;
      throw const BrowserHardwareException(BrowserHardwareFailure.timeout);
    } finally {
      _blePending = false;
    }
  }

  Future<void> connect() async {
    final selected = _device;
    if (_disposed || selected == null || !selected.canConnect) throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
    if (_blePending) throw const BrowserHardwareException(BrowserHardwareFailure.busy);
    if (selected.connected) return;
    final run = ++_bleRun;
    _blePending = true;
    try {
      final pending = selected.connect().then((_) {
        if (_disposed || run != _bleRun) {
          selected.disconnect();
          throw const BrowserHardwareException(BrowserHardwareFailure.cancelled);
        }
      });
      await pending.timeout(bleTimeout);
      if (_disposed || run != _bleRun) throw const BrowserHardwareException(BrowserHardwareFailure.cancelled);
      _changed();
    } on TimeoutException {
      if (run == _bleRun) ++_bleRun;
      selected.disconnect();
      throw const BrowserHardwareException(BrowserHardwareFailure.timeout);
    } finally {
      _blePending = false;
    }
  }

  void disconnect({bool forget = false}) {
    ++_bleRun;
    if (forget) {
      _forgetDevice();
    } else {
      _device?.disconnect();
    }
    _changed();
  }

  Future<List<String>> readNdef() async {
    if (_disposed || !capabilities.nfc) throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
    if (_nfcPending) throw const BrowserHardwareException(BrowserHardwareFailure.busy);
    final run = ++_nfcRun;
    _nfcPending = true;
    try {
      final records = await _driver.readNdef().timeout(nfcTimeout);
      if (_disposed || run != _nfcRun) throw const BrowserHardwareException(BrowserHardwareFailure.cancelled);
      return records;
    } on TimeoutException {
      throw const BrowserHardwareException(BrowserHardwareFailure.timeout);
    } finally {
      _driver.cancelNdef();
      _nfcPending = false;
    }
  }

  void cancelNdef() {
    ++_nfcRun;
    _driver.cancelNdef();
  }

  @override
  void dispose() {
    _disposed = true;
    disconnect(forget: true);
    cancelNdef();
    super.dispose();
  }
}
