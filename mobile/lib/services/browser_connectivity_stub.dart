import 'browser_connectivity.dart';

BrowserHardwareDriver createBrowserHardwareDriver() => _UnsupportedBrowserDriver();

class _UnsupportedBrowserDriver implements BrowserHardwareDriver {
  @override
  BrowserHardwareCapabilities get capabilities => const BrowserHardwareCapabilities(secureContext: false, bluetoothApi: false, nfcApi: false);
  @override
  Future<BrowserBluetoothDevice> selectDevice() async => throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
  @override
  Future<List<String>> readNdef() async => throw const BrowserHardwareException(BrowserHardwareFailure.unsupported);
  @override
  void cancelNdef() {}
}
