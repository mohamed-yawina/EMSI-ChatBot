import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

import '../services/ndef_preview.dart';
import '../widgets/emsi_brand.dart';
import '../theme/app_theme.dart';

class ConnectivityScreen extends StatefulWidget {
  const ConnectivityScreen({super.key, this.nfcFirst = false});
  final bool nfcFirst;

  @override
  State<ConnectivityScreen> createState() => _ConnectivityScreenState();
}

class _ConnectivityScreenState extends State<ConnectivityScreen>
    with WidgetsBindingObserver {
  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final _devices = <String, ScanResult>{};
  StreamSubscription<List<ScanResult>>? _results;
  StreamSubscription<bool>? _scanState;
  Timer? _nfcTimer;
  bool _bleBusy = false;
  bool _nfcBusy = false;
  int _bleRun = 0;
  int _nfcRun = 0;
  String _bleStatus = 'Prêt à rechercher';
  String _nfcStatus = 'Disponibilité à vérifier';
  List<String> _records = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _startBle() async {
    if (!_supported || _bleBusy) return;
    final run = ++_bleRun;
    setState(() {
      _bleBusy = true;
      _devices.clear();
      _bleStatus = 'Recherche en cours…';
    });
    try {
      if (!await FlutterBluePlus.isSupported) {
        throw UnsupportedError('BLE indisponible');
      }
      if (!mounted || run != _bleRun) return;
      _results = FlutterBluePlus.onScanResults.listen(
        (results) {
          if (!mounted || run != _bleRun) return;
          setState(() {
            for (final result in results) {
              _devices[result.device.remoteId.toString()] = result;
            }
          });
        },
        onError: (Object _) => unawaited(_stopBle('Erreur de recherche BLE.')),
      );
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
      if (!mounted || run != _bleRun) {
        await FlutterBluePlus.stopScan();
        return;
      }
      _scanState = FlutterBluePlus.isScanning.listen((scanning) {
        if (!scanning && mounted && run == _bleRun) {
          unawaited(_stopBle('Recherche terminée.'));
        }
      });
    } catch (_) {
      if (mounted && run == _bleRun) {
        await _stopBle(
          'BLE indisponible. Vérifiez Bluetooth et les autorisations à proximité.',
        );
      }
    }
  }

  Future<void> _stopBle(String status) async {
    if (!_bleBusy) return;
    final run = ++_bleRun;
    await _results?.cancel();
    await _scanState?.cancel();
    _results = null;
    _scanState = null;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {
      status = 'Impossible de confirmer l’arrêt BLE.';
    }
    if (mounted && run == _bleRun) {
      setState(() {
        _bleBusy = false;
        _bleStatus = status;
      });
    }
  }

  Future<void> _startNfc({required bool scan}) async {
    if (!_supported || _nfcBusy) return;
    final run = ++_nfcRun;
    setState(() {
      _nfcBusy = true;
      _records = [];
      _nfcStatus = 'Vérification NFC…';
    });
    try {
      final availability = await NfcManager.instance.checkAvailability();
      if (!mounted || run != _nfcRun) return;
      if (availability != NfcAvailability.enabled || !scan) {
        setState(() {
          _nfcBusy = false;
          _nfcStatus = switch (availability) {
            NfcAvailability.enabled => 'NFC disponible',
            NfcAvailability.disabled => 'Activez NFC dans les paramètres.',
            NfcAvailability.unsupported => 'NFC non pris en charge.',
          };
        });
        return;
      }
      await NfcManager.instance.startSession(
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
          NfcPollingOption.iso18092,
        },
        onDiscovered: (tag) {
          if (!mounted || run != _nfcRun) return;
          try {
            final message = NdefAndroid.from(tag)?.cachedNdefMessage;
            setState(() {
              _records =
                  message?.records
                      .take(16)
                      .map(
                        (record) => ndefPreview(
                          record.type,
                          record.payload,
                          wellKnown: record.typeNameFormat.name == 'wellKnown',
                        ),
                      )
                      .toList() ??
                  [];
            });
            unawaited(
              _stopNfc(
                _records.isEmpty
                    ? 'Aucun enregistrement NDEF lisible.'
                    : 'Tag NDEF lu.',
              ),
            );
          } catch (_) {
            unawaited(_stopNfc('Lecture NDEF impossible.'));
          }
        },
      );
      if (!mounted || run != _nfcRun) {
        await NfcManager.instance.stopSession();
        return;
      }
      setState(() => _nfcStatus = 'Approchez un tag NFC…');
      _nfcTimer = Timer(
        const Duration(seconds: 20),
        () => unawaited(_stopNfc('Délai NFC dépassé.')),
      );
    } catch (_) {
      if (mounted && run == _nfcRun) {
        await _stopNfc('NFC indisponible ou lecture impossible.');
      }
    }
  }

  Future<void> _stopNfc(String status) async {
    if (!_nfcBusy) return;
    final run = ++_nfcRun;
    _nfcTimer?.cancel();
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {
      status = 'Session NFC indisponible ou arrêt non confirmé.';
    }
    if (mounted && run == _nfcRun) {
      setState(() {
        _nfcBusy = false;
        _nfcStatus = status;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      unawaited(_stopBle('Recherche interrompue.'));
      unawaited(_stopNfc('Lecture interrompue.'));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_stopBle('Recherche arrêtée.'));
    unawaited(_stopNfc('Lecture arrêtée.'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices.values.toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    final colors = Theme.of(context).colorScheme;
    final availability = Chip(
      avatar: Icon(_supported ? Icons.smartphone : Icons.info_outline, color: _supported ? colors.onPrimaryContainer : colors.onSurfaceVariant),
      backgroundColor: _supported ? colors.primaryContainer : colors.surfaceContainerLow,
      label: Text(_supported ? 'Android · À vérifier' : 'Plateforme non compatible', style: TextStyle(color: _supported ? colors.onPrimaryContainer : colors.onSurfaceVariant)),
    );
    final blePanel = EmsiSectionCard(title: 'Bluetooth Low Energy', icon: Icons.bluetooth, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          availability,
          Text(_supported ? _bleStatus : 'Non pris en charge'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _supported && !_bleBusy ? _startBle : null,
                child: const Text('Rechercher'),
              ),
              OutlinedButton(
                onPressed: _bleBusy
                    ? () => _stopBle('Recherche arrêtée.')
                    : null,
                child: const Text('Arrêter BLE'),
              ),
            ],
          ),
          for (final result in devices)
            ListTile(
              leading: const Icon(Icons.bluetooth),
              title: Text(
                result.advertisementData.advName.isNotEmpty
                    ? result.advertisementData.advName
                    : (result.device.platformName.isNotEmpty
                          ? result.device.platformName
                          : 'Appareil sans nom'),
              ),
              subtitle: Text('RSSI : ${result.rssi} dBm'),
            ),
          ]));
    final nfcPanel = EmsiSectionCard(title: 'NFC / NDEF', icon: Icons.nfc, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          availability,
          Text(_supported ? _nfcStatus : 'Non pris en charge'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _supported && !_nfcBusy
                    ? () => _startNfc(scan: false)
                    : null,
                child: const Text('Vérifier NFC'),
              ),
              FilledButton(
                onPressed: _supported && !_nfcBusy
                    ? () => _startNfc(scan: true)
                    : null,
                child: const Text('Lire un tag'),
              ),
              OutlinedButton(
                onPressed: _nfcBusy ? () => _stopNfc('Lecture arrêtée.') : null,
                child: const Text('Arrêter NFC'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Lecture seule. Les contenus des tags sont affichés comme texte non vérifié.',
          ),
          for (final record in _records) SelectableText(record),
          ]));
    return Scaffold(
      appBar: AppBar(title: const Text('Connectivité')),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.utilityWidth),
        child: ListView(padding: const EdgeInsets.all(AppTheme.space), children: [
          if (!_supported) const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('Recherche BLE et NFC indisponibles sur cette plateforme. Utilisez un appareil Android compatible.')),
          widget.nfcFirst ? nfcPanel : blePanel,
          const SizedBox(height: AppTheme.space),
          widget.nfcFirst ? blePanel : nfcPanel,
        ],
      )))),
    );
  }
}
