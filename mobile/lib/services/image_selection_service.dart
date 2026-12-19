import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

const int maxChatImageBytes = 5 * 1024 * 1024;

enum ChatImageSource { gallery, camera }

class SelectedChatImage {
  const SelectedChatImage({
    required this.bytes,
    required this.mimeType,
    required this.fileName,
    this.source = ChatImageSource.gallery,
  });

  final Uint8List bytes;
  final String mimeType;
  final String fileName;
  final ChatImageSource source;
}

abstract interface class ChatImagePicker {
  bool get supportsCamera;
  Future<SelectedChatImage?> pickImage({
    ChatImageSource source = ChatImageSource.gallery,
  });
}

class PlatformChatImagePicker implements ChatImagePicker {
  PlatformChatImagePicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  bool get supportsCamera =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<SelectedChatImage?> pickImage({
    ChatImageSource source = ChatImageSource.gallery,
  }) async {
    final camera = source == ChatImageSource.camera;
    if (camera && !supportsCamera) {
      throw const FormatException(
        'Appareil photo indisponible sur cette plateforme.',
      );
    }
    final selected = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: CameraDevice.rear,
      maxWidth: camera ? 2048 : null,
      maxHeight: camera ? 2048 : null,
      imageQuality: camera ? 85 : null,
      requestFullMetadata: false,
    );
    if (selected == null) return null;
    final length = await selected.length();
    if (length <= 0 || length > maxChatImageBytes) {
      throw const FormatException('L’image doit faire au maximum 5 Mo.');
    }
    final bytes = await selected.readAsBytes();
    if (bytes.isEmpty || bytes.length > maxChatImageBytes) {
      throw const FormatException('L’image doit faire au maximum 5 Mo.');
    }
    final mime = _sniffMimeType(bytes);
    if (mime == null) {
      throw const FormatException('Formats acceptés : JPEG, PNG et WebP.');
    }
    return SelectedChatImage(
      bytes: bytes,
      mimeType: mime,
      fileName: _safeDisplayName(selected.name),
      source: source,
    );
  }
}

String? _sniffMimeType(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

String _safeDisplayName(String original) {
  final leaf = original.replaceAll('\\', '/').split('/').last;
  final safe = leaf.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  if (safe.isEmpty) return 'image';
  return safe.length > 80 ? safe.substring(0, 80) : safe;
}
