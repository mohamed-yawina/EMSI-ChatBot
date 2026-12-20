import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/image_selection_service.dart';
import '../theme/app_theme.dart';

typedef ChatCameraCapture = Future<SelectedChatImage?> Function(
  BuildContext context,
);

Future<SelectedChatImage?> openLiveCamera(
  BuildContext context, {
  required bool Function() isAuthorized,
  Stream<Object?>? sessionChanges,
}) {
  if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
    throw const FormatException('Caméra indisponible sur cette plateforme.');
  }
  return Navigator.of(context).push<SelectedChatImage>(
    MaterialPageRoute(
      builder: (_) => LiveCameraScreen(
        isAuthorized: isAuthorized,
        sessionChanges: sessionChanges,
      ),
    ),
  );
}

class LiveCameraScreen extends StatefulWidget {
  const LiveCameraScreen({
    super.key,
    required this.isAuthorized,
    this.sessionChanges,
    this.listCameras = availableCameras,
    this.createController,
  });

  final bool Function() isAuthorized;
  final Stream<Object?>? sessionChanges;
  final Future<List<CameraDescription>> Function() listCameras;
  final CameraController Function(CameraDescription)? createController;

  @override
  State<LiveCameraScreen> createState() => _LiveCameraScreenState();
}

class _LiveCameraScreenState extends State<LiveCameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  CameraDescription? _selectedCamera;
  SelectedChatImage? _photo;
  StreamSubscription<Object?>? _sessionSubscription;
  Future<void> _operations = Future.value();
  bool _busy = false;
  bool _foreground = true;
  bool _closing = false;
  int _generation = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sessionSubscription = widget.sessionChanges?.listen(
      (_) {
        if (mounted && !widget.isAuthorized()) _close();
      },
      onError: (Object _) {
        if (mounted) _close();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  bool _current(int generation) =>
      mounted &&
      !_closing &&
      _foreground &&
      generation == _generation &&
      widget.isAuthorized();

  void _enqueue(Future<void> Function() operation) {
    _operations = _operations.then((_) => operation()).catchError((Object _) {
      if (mounted && !_closing && _foreground) {
        setState(() {
          _busy = false;
          _error = 'Caméra indisponible. Réessayez.';
        });
      }
    });
  }

  Future<void> _disposeController(CameraController? controller) async {
    try {
      await controller?.dispose();
    } catch (_) {
      /* Hardware may already be disconnected. */
    }
  }

  String _cameraError(Object error) {
    if (error is FormatException) return error.message;
    if (error is CameraException) {
      final code = error.code.toLowerCase();
      if (code.contains('denied') ||
          code.contains('restricted') ||
          code.contains('permission')) {
        return 'Accès à la caméra refusé. Vérifiez les autorisations${kIsWeb ? ' et utilisez HTTPS ou localhost' : ''}.';
      }
      if (code.contains('notfound')) return 'Aucune caméra disponible.';
      if (code.contains('notreadable')) {
        return 'Caméra inaccessible ou déjà utilisée.';
      }
    }
    return 'Impossible d’utiliser la caméra. Vérifiez les autorisations et réessayez.';
  }

  void _start({CameraDescription? camera}) {
    if (_busy || !_foreground || _closing) return;
    if (!widget.isAuthorized()) {
      _close();
      return;
    }
    final generation = ++_generation;
    final previous = _controller;
    setState(() {
      _busy = true;
      _error = null;
      _controller = null;
      _photo = null;
    });
    _enqueue(() async {
      CameraController? candidate;
      try {
        await _disposeController(previous);
        if (!_current(generation)) return;
        if (_cameras.isEmpty) _cameras = await widget.listCameras();
        if (!_current(generation)) return;
        if (_cameras.isEmpty) {
          throw const FormatException('Aucune caméra disponible.');
        }
        final selected =
            camera ??
            _selectedCamera ??
            _cameras.firstWhere(
              (item) => item.lensDirection == CameraLensDirection.back,
              orElse: () => _cameras.first,
            );
        _selectedCamera = selected;
        candidate =
            widget.createController?.call(selected) ??
            CameraController(
              selected,
              ResolutionPreset.high,
              enableAudio: false,
            );
        await candidate.initialize();
        if (!_current(generation)) return;
        setState(() => _controller = candidate);
        candidate = null; // Ownership passes to the active preview.
      } catch (error) {
        if (_current(generation)) {
          setState(() {
            _cameras = [];
            _selectedCamera = null;
            _error = _cameraError(error);
          });
        }
      } finally {
        await _disposeController(candidate);
        if (_current(generation)) setState(() => _busy = false);
      }
    });
  }

  void _capture() {
    final controller = _controller;
    if (_busy || controller == null || !controller.value.isInitialized) return;
    if (!widget.isAuthorized()) {
      _close();
      return;
    }
    final generation = _generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    _enqueue(() async {
      try {
        if (!_current(generation)) return;
        final file = await controller.takePicture();
        if (!_current(generation)) return;
        final image = await validateChatImage(
          file,
          source: ChatImageSource.camera,
        );
        if (!_current(generation)) return;
        setState(() {
          _photo = image;
          _controller = null;
        });
        await _disposeController(controller);
      } catch (error) {
        if (_current(generation)) setState(() => _error = _cameraError(error));
      } finally {
        if (_current(generation)) setState(() => _busy = false);
      }
    });
  }

  void _interrupt() {
    _generation++;
    final controller = _controller;
    _controller = null;
    _photo = null;
    _busy = false;
    _enqueue(() => _disposeController(controller));
  }

  void _close([SelectedChatImage? photo]) {
    if (_closing) return;
    _closing = true;
    final result = widget.isAuthorized() ? photo : null;
    if (mounted) {
      setState(_interrupt);
      Navigator.of(context).pop(result);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (mounted && !_closing) setState(() => _foreground = true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached ||
        (state == AppLifecycleState.inactive && _controller != null)) {
      if (mounted && !_closing) {
        setState(() {
          _foreground = false;
          _interrupt();
        });
      }
    }
  }

  @override
  void dispose() {
    _closing = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sessionSubscription?.cancel());
    _interrupt();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final photo = _photo;
    final ready = controller?.value.isInitialized == true;
    final colors = Theme.of(context).colorScheme;
    return PopScope<SelectedChatImage>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_closing && mounted) {
          _closing = true;
          setState(_interrupt);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Appareil photo'),
          leading: IconButton(
            tooltip: 'Annuler',
            onPressed: _close,
            icon: const Icon(Icons.close),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.utilityWidth,
              ),
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.space),
                children: [
                  Text(
                    photo != null
                        ? 'Vérifiez votre photo'
                        : 'Aperçu de la caméra',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                      child: SizedBox(
                        height: (MediaQuery.sizeOf(context).height * 0.48)
                            .clamp(160.0, 480.0)
                            .toDouble(),
                        child: ColoredBox(
                          color: colors.surfaceContainer,
                          child: Center(
                            child: photo != null
                                ? Image.memory(
                                    photo.bytes,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) =>
                                        const Text('Aperçu indisponible'),
                                  )
                                : ready
                                ? CameraPreview(controller!)
                                : _busy
                                ? const CircularProgressIndicator(
                                    semanticsLabel: 'Ouverture de la caméra',
                                  )
                                : const Icon(
                                    Icons.no_photography_outlined,
                                    size: 48,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (photo != null) ...[
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _start(),
                          icon: const Icon(Icons.cameraswitch_outlined),
                          label: const Text('Reprendre'),
                        ),
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _close(photo),
                          icon: const Icon(Icons.check),
                          label: const Text('Confirmer'),
                        ),
                      ] else ...[
                        if (!ready)
                          OutlinedButton.icon(
                            onPressed: _busy || !_foreground
                                ? null
                                : () => _start(),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Ouvrir la caméra'),
                          ),
                        FilledButton.icon(
                          onPressed: _busy || !ready ? null : _capture,
                          icon: const Icon(Icons.photo_camera),
                          label: const Text('Capturer'),
                        ),
                        if (_cameras.length > 1)
                          OutlinedButton.icon(
                            onPressed: _busy || !ready
                                ? null
                                : () {
                                    final next =
                                        (_cameras.indexOf(_selectedCamera!) +
                                            1) %
                                        _cameras.length;
                                    _start(camera: _cameras[next]);
                                  },
                            icon: const Icon(Icons.cameraswitch),
                            label: const Text('Changer de caméra'),
                          ),
                      ],
                      TextButton(
                        onPressed: _close,
                        child: const Text('Annuler'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'La photo reste dans le brouillon jusqu’à son envoi explicite dans le chat.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
