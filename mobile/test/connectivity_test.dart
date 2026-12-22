import 'dart:async';

import 'package:emsi_chatbot/screens/connectivity_screen.dart';
import 'package:emsi_chatbot/services/browser_connectivity.dart';
import 'package:emsi_chatbot/services/ndef_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Web NDEF uses separated text encoding and full URI payloads', () {
    expect(webNdefPreview('text', [0x42, 0x6f, 0x6e], encoding: 'utf-8'), 'Bon');
    expect(webNdefPreview('text', [0xfe, 0xff, 0, 0x41], encoding: 'utf-16'), 'A');
    expect(webNdefPreview('url', 'https://example.org'.codeUnits), 'https://example.org');
    expect(webNdefPreview('mime', [0x04, 0x41]), 'Hex : 04 41');
    expect(webNdefPreview('text', List.filled(600, 65)), hasLength(514));
  });

  test('browser capabilities are independent and require a secure context', () {
    const insecure = BrowserHardwareCapabilities(secureContext: false, bluetoothApi: true, nfcApi: true);
    expect(insecure.bluetooth, isFalse);
    expect(insecure.nfc, isFalse);
    const bluetoothOnly = BrowserHardwareCapabilities(secureContext: true, bluetoothApi: true, nfcApi: false);
    expect(bluetoothOnly.bluetooth, isTrue);
    expect(bluetoothOnly.nfc, isFalse);
  });

  test('insecure browser rejects hardware operations before invoking the driver', () async {
    final driver = _TestBrowserDriver(secure: false);
    final service = BrowserConnectivity(driver: driver);
    addTearDown(service.dispose);
    final unsupported = isA<BrowserHardwareException>().having((e) => e.failure, 'failure', BrowserHardwareFailure.unsupported);
    await expectLater(service.selectDevice(), throwsA(unsupported));
    await expectLater(service.readNdef(), throwsA(unsupported));
    expect(driver.chooseCalls, 0);
    expect(driver.readCalls, 0);
    expect(service.selectedName, isNull);
  });

  test('selection never connects and cancelled or timed-out devices cannot be retained', () async {
    final driver = _TestBrowserDriver();
    final service = BrowserConnectivity(driver: driver, bleTimeout: const Duration(milliseconds: 20));
    addTearDown(service.dispose);
    final selection = service.selectDevice();
    expect(driver.chooseCalls, 1);
    driver.chooser.complete(driver.device);
    await selection;
    expect(service.selectedName, 'Test device');
    expect(driver.device.connectCalls, 0);
    await service.connect();
    expect(driver.device.connectCalls, 1);
    expect(service.connected, isTrue);
    service.disconnect(forget: true);
    expect(driver.device.disposed, isTrue);
    final late = _TestDevice();
    driver.chooser = Completer<BrowserBluetoothDevice>();
    final cancelled = service.selectDevice();
    final cancelledExpectation = expectLater(cancelled, throwsA(isA<BrowserHardwareException>().having((e) => e.failure, 'failure', BrowserHardwareFailure.cancelled)));
    service.disconnect(forget: true);
    driver.chooser.complete(late);
    await cancelledExpectation;
    expect(late.disposed, isTrue);
    expect(service.selectedName, isNull);
    driver.chooser = Completer<BrowserBluetoothDevice>();
    await expectLater(service.selectDevice(), throwsA(isA<BrowserHardwareException>().having((e) => e.failure, 'failure', BrowserHardwareFailure.timeout)));
    final overdue = _TestDevice();
    driver.chooser.complete(overdue);
    await Future<void>.delayed(Duration.zero);
    expect(overdue.disposed, isTrue);
    expect(service.selectedName, isNull);
  });

  test('NDEF completion and cancellation stop the underlying session', () async {
    final driver = _TestBrowserDriver();
    final service = BrowserConnectivity(driver: driver);
    addTearDown(service.dispose);
    final read = service.readNdef();
    driver.reading.complete(['https://example.org']);
    expect(await read, ['https://example.org']);
    expect(driver.cancelCalls, 1);
    driver.reading = Completer<List<String>>();
    final cancelled = service.readNdef();
    final expectation = expectLater(cancelled, throwsA(isA<BrowserHardwareException>()));
    service.cancelNdef();
    await expectation;
    expect(driver.cancelCalls, 3);
  });

  test('late GATT completion after leaving cannot retain a connection', () async {
    final driver = _TestBrowserDriver();
    final service = BrowserConnectivity(driver: driver);
    addTearDown(service.dispose);
    final selection = service.selectDevice();
    driver.chooser.complete(driver.device);
    await selection;
    driver.device.pendingConnection = Completer<void>();
    final connection = service.connect();
    final expectation = expectLater(connection, throwsA(isA<BrowserHardwareException>()));
    service.disconnect(forget: true);
    driver.device.pendingConnection!.complete();
    await expectation;
    expect(driver.device.connected, isFalse);
    expect(service.selectedName, isNull);
  });

  test('Web NFC timeout cancels the reader', () async {
    final driver = _TestBrowserDriver();
    final service = BrowserConnectivity(driver: driver, nfcTimeout: const Duration(milliseconds: 10));
    addTearDown(service.dispose);
    await expectLater(service.readNdef(), throwsA(isA<BrowserHardwareException>().having((e) => e.failure, 'failure', BrowserHardwareFailure.timeout)));
    expect(driver.cancelCalls, 1);
  });

  testWidgets('Web selection and GATT consent are separate, tag URLs remain inert', (tester) async {
    final driver = _TestBrowserDriver();
    final service = BrowserConnectivity(driver: driver);
    addTearDown(service.dispose);
    await tester.pumpWidget(MaterialApp(home: ConnectivityScreen(browserConnectivity: service)));
    final chooser = find.widgetWithText(FilledButton, 'Choisir un appareil');
    expect(tester.widget<FilledButton>(chooser).onPressed, isNotNull);
    expect(driver.chooseCalls, 0);
    expect(find.text('Connecter GATT'), findsNothing);
    await tester.tap(chooser);
    driver.chooser.complete(driver.device);
    await tester.pumpAndSettle();
    expect(find.text('Test device'), findsOneWidget);
    expect(driver.device.connectCalls, 0);
    final connect = find.text('Connecter GATT');
    await tester.ensureVisible(connect);
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(driver.device.connectCalls, 1);
    expect(find.text('Connecté · RSSI indisponible'), findsOneWidget);
    final read = find.text('Lire un tag');
    await tester.ensureVisible(read);
    await tester.tap(read);
    driver.reading.complete(['https://example.org']);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SelectableText, 'https://example.org'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(driver.device.disposed, isTrue);
  });

  testWidgets('Web Bluetooth-only capability leaves NFC disabled', (tester) async {
    final service = BrowserConnectivity(driver: _TestBrowserDriver(nfc: false));
    addTearDown(service.dispose);
    await tester.pumpWidget(MaterialApp(home: ConnectivityScreen(browserConnectivity: service)));
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Choisir un appareil')).onPressed, isNotNull);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lire un tag')).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('NDEF text and URI display as inert text', () {
    expect(ndefPreview([0x54], [2, 102, 114, 66, 111, 110], wellKnown: true), 'Bon');
    expect(ndefPreview([0x55], [4, ...'example.org'.codeUnits], wellKnown: true), 'https://example.org');
    expect(ndefPreview([0x54], [63, 1], wellKnown: true), 'Hex : 3f 01');
    expect(ndefPreview([0x55], [4, 65], wellKnown: false), 'Hex : 04 41');
  });

  testWidgets('unsupported platforms disable hardware scanning', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(const MaterialApp(home: ConnectivityScreen()));
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Rechercher')).onPressed, isNull);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lire un tag')).onPressed, isNull);
      expect(find.text('Non pris en charge'), findsNWidgets(2));
      expect(find.text('Plateforme non compatible'), findsNWidgets(2));
      await tester.pumpWidget(const MaterialApp(home: ConnectivityScreen(nfcFirst: true)));
      expect(tester.getTopLeft(find.text('NFC / NDEF')).dy, lessThan(tester.getTopLeft(find.text('Bluetooth Low Energy')).dy));
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lire un tag')).onPressed, isNull);
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

class _TestBrowserDriver implements BrowserHardwareDriver {
  _TestBrowserDriver({this.nfc = true, this.secure = true});
  final bool nfc, secure;
  final device = _TestDevice();
  Completer<BrowserBluetoothDevice> chooser = Completer();
  Completer<List<String>> reading = Completer();
  int chooseCalls = 0, cancelCalls = 0, readCalls = 0;
  bool _readingActive = false;
  @override
  BrowserHardwareCapabilities get capabilities => BrowserHardwareCapabilities(secureContext: secure, bluetoothApi: true, nfcApi: nfc);
  @override
  Future<BrowserBluetoothDevice> selectDevice() { chooseCalls++; return chooser.future; }
  @override
  Future<List<String>> readNdef() { readCalls++; _readingActive = true; return reading.future; }
  @override
  void cancelNdef() {
    cancelCalls++;
    if (_readingActive && !reading.isCompleted) reading.completeError(const BrowserHardwareException(BrowserHardwareFailure.cancelled));
    _readingActive = false;
  }
}

class _TestDevice implements BrowserBluetoothDevice {
  @override
  String get name => 'Test device';
  @override
  bool get canConnect => !disposed;
  @override
  bool connected = false;
  bool disposed = false;
  int connectCalls = 0;
  Completer<void>? pendingConnection;
  @override
  Stream<void> get disconnected => const Stream.empty();
  @override
  Future<void> connect() async { connectCalls++; await pendingConnection?.future; connected = true; }
  @override
  void disconnect() { connected = false; }
  @override
  void dispose() { disposed = true; disconnect(); }
}
