import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

import '../services/ndef_preview.dart';
import '../services/browser_connectivity.dart';
import '../widgets/emsi_brand.dart';
import '../theme/app_theme.dart';

class ConnectivityScreen extends StatefulWidget {
  const ConnectivityScreen({super.key, this.nfcFirst = false, this.browserConnectivity});
  final bool nfcFirst;
  final BrowserConnectivity? browserConnectivity;

  @override
  State<ConnectivityScreen> createState() => _ConnectivityScreenState();
}

class _ConnectivityScreenState extends State<ConnectivityScreen>
    with WidgetsBindingObserver {
  bool get _nativeSupported => !_webMode && defaultTargetPlatform == TargetPlatform.android;
  bool get _webMode => kIsWeb || widget.browserConnectivity != null;
  late final BrowserConnectivity? _browser;
  bool get _bleSupported => _nativeSupported || (_browser?.capabilities.bluetooth ?? false);
  bool get _nfcSupported => _nativeSupported || (_browser?.capabilities.nfc ?? false);
  bool _webWasConnected = false;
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
    _browser = _webMode ? widget.browserConnectivity ?? BrowserConnectivity() : null;
    _browser?.addListener(_browserChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  void _browserChanged() {
    if (!mounted) return;
    final connected = _browser?.connected ?? false;
    setState(() {
      if (_webWasConnected && !connected && !_bleBusy) _bleStatus = 'Connexion Bluetooth terminée.';
      _webWasConnected = connected;
    });
  }

  String _browserError(Object error) => switch (error is BrowserHardwareException ? error.failure : BrowserHardwareFailure.failed) {
    BrowserHardwareFailure.cancelled => 'Opération annulée.',
    BrowserHardwareFailure.denied => 'Autorisation refusée ou bloquée par le navigateur.',
    BrowserHardwareFailure.busy => 'Une opération est encore en cours. Fermez la boîte de dialogue du navigateur puis réessayez.',
    BrowserHardwareFailure.unavailable => 'Matériel indisponible. Vérifiez la radio et la compatibilité.',
    BrowserHardwareFailure.timeout => 'Délai dépassé. Fermez toute boîte de dialogue encore ouverte.',
    BrowserHardwareFailure.unsupported => 'Cette fonction est indisponible sur ce navigateur.',
    BrowserHardwareFailure.failed => 'Opération impossible. Vérifiez le matériel et les autorisations.',
  };

  Future<void> _startWebBle({required bool connect}) async {
    final browser = _browser;
    if (browser == null || !_bleSupported || _bleBusy) return;
    final run = ++_bleRun;
    setState(() {
      _bleBusy = true;
      _bleStatus = connect ? 'Connexion GATT en cours…' : 'Choisissez un appareil dans le navigateur…';
    });
    try {
      if (connect) {
        await browser.connect();
      } else {
        await browser.selectDevice();
      }
      if (!mounted || run != _bleRun) return;
      setState(() => _bleStatus = connect ? 'Connexion GATT établie.' : 'Appareil sélectionné. Connexion facultative.');
    } catch (error) {
      if (mounted && run == _bleRun) setState(() => _bleStatus = _browserError(error));
    } finally {
      if (mounted && run == _bleRun) setState(() => _bleBusy = false);
    }
  }

  Future<void> _startBle() async {
    if (_webMode) {
      await _startWebBle(connect: false);
      return;
    }
    if (!_nativeSupported || _bleBusy) return;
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
    if (_webMode) {
      final browser = _browser;
      if (!_bleBusy && browser?.selectedName == null) return;
      final choosing = _bleBusy && browser?.selectedName == null;
      ++_bleRun;
      browser?.disconnect(forget: true);
      if (mounted) setState(() { _bleBusy = false; _bleStatus = choosing ? 'Sélection ignorée. Fermez la boîte de dialogue du navigateur si elle reste ouverte.' : status; });
      return;
    }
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
    if (_webMode) {
      await _startWebNfc(scan: scan);
      return;
    }
    if (!_nativeSupported || _nfcBusy) return;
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

  Future<void> _startWebNfc({required bool scan}) async {
    final browser = _browser;
    if (browser == null || !_nfcSupported || _nfcBusy) return;
    if (!scan) {
      setState(() => _nfcStatus = 'API Web NFC disponible. Le matériel et les autorisations seront vérifiés à la lecture.');
      return;
    }
    final run = ++_nfcRun;
    setState(() { _nfcBusy = true; _records = []; _nfcStatus = 'Autorisez la lecture puis approchez un tag NFC…'; });
    try {
      final records = await browser.readNdef();
      if (!mounted || run != _nfcRun) return;
      setState(() { _records = records; _nfcStatus = records.isEmpty ? 'Aucun enregistrement NDEF lisible.' : 'Tag NDEF lu.'; });
    } catch (error) {
      if (mounted && run == _nfcRun) setState(() => _nfcStatus = _browserError(error));
    } finally {
      if (mounted && run == _nfcRun) setState(() => _nfcBusy = false);
    }
  }

  Future<void> _stopNfc(String status) async {
    if (!_nfcBusy) return;
    final run = ++_nfcRun;
    if (_webMode) {
      _browser?.cancelNdef();
      if (mounted) setState(() { _nfcBusy = false; _nfcStatus = status; });
      return;
    }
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
    if (_webMode) {
      ++_bleRun;
      ++_nfcRun;
      _browser?.removeListener(_browserChanged);
      if (widget.browserConnectivity == null) {
        _browser?.dispose();
      } else {
        _browser?.disconnect(forget: true);
        _browser?.cancelNdef();
      }
    } else {
      unawaited(_stopBle('Recherche arrêtée.'));
      unawaited(_stopNfc('Lecture arrêtée.'));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices.values.toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    final colors = Theme.of(context).colorScheme;
    final browser = _browser;
    Widget availability(bool supported) => Chip(
      avatar: Icon(supported ? (_webMode ? Icons.language : Icons.smartphone) : Icons.info_outline, color: supported ? colors.onPrimaryContainer : colors.onSurfaceVariant),
      backgroundColor: supported ? colors.primaryContainer : colors.surfaceContainerLow,
      label: Text(supported ? (_webMode ? 'Web · API disponible' : 'Android · À vérifier') :
        _webMode && !(browser?.capabilities.secureContext ?? false) ? 'Web · HTTPS requis' : 'Plateforme non compatible',
        style: TextStyle(color: supported ? colors.onPrimaryContainer : colors.onSurfaceVariant)),
    );
    final blePanel = EmsiSectionCard(title: 'Bluetooth Low Energy', icon: Icons.bluetooth, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          availability(_bleSupported),
          Text(_bleSupported ? _bleStatus : 'Non pris en charge'),
          if (_webMode && _bleSupported) const Text('Le navigateur sélectionne un appareil. RSSI et recherche continue indisponibles.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _bleSupported && !_bleBusy ? _startBle : null,
                child: Text(_webMode ? 'Choisir un appareil' : 'Rechercher'),
              ),
              if (browser != null && browser.selectedName != null) ...[
                OutlinedButton(onPressed: !_bleBusy && browser.canConnect && !browser.connected ? () => _startWebBle(connect: true) : null,
                  child: const Text('Connecter GATT')),
                OutlinedButton(onPressed: browser.connected && !_bleBusy ? browser.disconnect : null,
                  child: const Text('Déconnecter')),
              ],
              OutlinedButton(
                onPressed: _bleBusy
                    ? () => _stopBle('Recherche arrêtée.')
                    : null,
                child: const Text('Arrêter BLE'),
              ),
            ],
          ),
          if (browser != null && browser.selectedName != null) ListTile(
            leading: const Icon(Icons.bluetooth), title: Text(browser.selectedName!),
            subtitle: Text(browser.connected ? 'Connecté · RSSI indisponible' : 'Sélectionné · RSSI indisponible'),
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
          availability(_nfcSupported),
          Text(_nfcSupported ? _nfcStatus : 'Non pris en charge'),
          if (_webMode && _nfcSupported) const Text('Web NFC requiert un navigateur Android compatible et un tag NDEF.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _nfcSupported && !_nfcBusy
                    ? () => _startNfc(scan: false)
                    : null,
                child: const Text('Vérifier NFC'),
              ),
              FilledButton(
                onPressed: _nfcSupported && !_nfcBusy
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
          if (!_bleSupported && !_nfcSupported) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_webMode
            ? 'Les API Bluetooth et NFC ne sont pas disponibles dans ce contexte. Utilisez un navigateur compatible en HTTPS ou Android natif.'
            : 'Recherche BLE et NFC indisponibles sur cette plateforme. Utilisez un appareil Android compatible.')),
          widget.nfcFirst ? nfcPanel : blePanel,
          const SizedBox(height: AppTheme.space),
          widget.nfcFirst ? blePanel : nfcPanel,
        ],
      )))),
    );
  }
}
