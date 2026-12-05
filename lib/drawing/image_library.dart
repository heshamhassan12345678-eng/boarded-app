import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Pictures used on the board: stored as files in the app's data folder, named by
/// their content, and decoded once (at most [maxSide] px wide) when first drawn.
class ImageLibrary extends ChangeNotifier {
  ImageLibrary(this._folder);

  /// Where the picture files live (created on first use); null keeps them in memory only.
  final Future<Directory> Function()? _folder;

  static const int maxSide = 2048;

  final Map<String, ui.Image> _images = {};

  /// Goes up each time a picture finishes loading (drawings that show it must repaint).
  int version = 0;
  final Map<String, Uint8List> _bytes = {};
  final Set<String> _loading = {};

  /// The decoded picture, or null while it loads (a placeholder is drawn meanwhile).
  ui.Image? imageFor(String id) {
    final image = _images[id];
    if (image == null && _loading.add(id)) _load(id);
    return image;
  }

  /// Stores a picture and returns its id (the same picture always gets the same id).
  Future<String> add(Uint8List bytes, String extension) async {
    final ext = extension.toLowerCase().replaceAll('.', '');
    final id = '${_fingerprint(bytes)}.${ext == 'jpeg' ? 'jpg' : ext}';
    _bytes[id] = bytes;
    final folder = _folder;
    if (folder != null) {
      final file = File('${(await folder()).path}/$id');
      if (!await file.exists()) {
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes, flush: true);
      }
    }
    return id;
  }

  Future<void> _load(String id) async {
    try {
      var bytes = _bytes[id];
      final folder = _folder;
      if (bytes == null && folder != null) {
        bytes = await File('${(await folder()).path}/$id').readAsBytes();
      }
      if (bytes == null) return;
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final big = descriptor.width > descriptor.height;
      final codec = await descriptor.instantiateCodec(
        targetWidth: big && descriptor.width > maxSide ? maxSide : null,
        targetHeight: !big && descriptor.height > maxSide ? maxSide : null,
      );
      _images[id] = (await codec.getNextFrame()).image;
      version++;
      notifyListeners();
    } catch (e) {
      debugPrint('Boarded: could not load picture $id: $e');
    }
  }

  /// Size of a picture's file content before decoding (for placing it at the right aspect).
  static Future<ui.Size> sizeOf(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final d = await ui.ImageDescriptor.encoded(buffer);
    return ui.Size(d.width.toDouble(), d.height.toDouble());
  }

  /// 64-bit FNV-1a hash plus the length, as hex: a stable file name without extra packages.
  static String _fingerprint(Uint8List bytes) {
    var h = 0xcbf29ce484222325; // 64-bit arithmetic wraps, as FNV expects
    for (final b in bytes) {
      h = (h ^ b) * 0x100000001b3;
    }
    String half(int v) => (v & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
    return '${half(h >> 32)}${half(h)}${bytes.length.toRadixString(16)}';
  }

  @override
  void dispose() {
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }
}
