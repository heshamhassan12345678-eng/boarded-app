import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../document/document_source.dart';

/// First-page pictures for the PDF picker, made one PDF at a time (light on a
/// small device), the newest request first (the tiles just scrolled into view),
/// and kept on disk so the next visit opens no PDF at all. A changed file gets
/// a new picture: the saved one is named after the file's path, size and time.
class ThumbnailQueue {
  ThumbnailQueue({
    required this.opener,
    this.folder,
    this.memory = 48,
    this.width = 240,
  });

  final DocumentOpener opener;

  /// Where pictures are kept between visits (null: not kept).
  final Future<Directory?> Function()? folder;

  /// How many pictures stay in memory.
  final int memory;

  /// The width pictures are made at, in pixels.
  final int width;

  final LinkedHashMap<String, ui.Image> _memory = LinkedHashMap();

  /// Waiting requests, the newest last.
  final LinkedHashMap<String, Completer<ui.Image?>> _waiting = LinkedHashMap();
  Future<Directory?>? _dir;
  bool _busy = false, _disposed = false;

  /// The first page of the PDF at [path], or null when it cannot be drawn or
  /// the request is cancelled. The picture is the caller's to dispose.
  Future<ui.Image?> request(String path) {
    final have = _memory.remove(path);
    if (have != null) {
      _memory[path] = have;
      return Future.value(have.clone());
    }
    final waiting = _waiting.remove(path) ?? Completer<ui.Image?>();
    _waiting[path] = waiting; // now the newest
    unawaited(_work());
    return waiting.future.then((image) => image?.clone());
  }

  /// The tile for [path] is gone: do not make its picture (unless already made).
  void cancel(String path) => _waiting.remove(path)?.complete(null);

  Future<void> _work() async {
    if (_busy) return;
    _busy = true;
    try {
      while (_waiting.isNotEmpty && !_disposed) {
        final path = _waiting.keys.last;
        final done = _waiting.remove(path)!;
        ui.Image? image;
        try {
          image = await _make(path);
        } catch (e) {
          debugPrint('Boarded: no picture for $path ($e).');
        }
        if (_disposed) {
          image?.dispose();
          done.complete(null);
          return;
        }
        if (image != null) {
          _memory[path] = image;
          while (_memory.length > memory) {
            _memory.remove(_memory.keys.first)!.dispose();
          }
        }
        done.complete(image);
      }
    } finally {
      _busy = false;
    }
  }

  Future<ui.Image> _make(String path) async {
    final stat = await File(path).stat();
    final name = _fnv('$path|${stat.size}|${stat.modified.toIso8601String()}');
    final dir = await (_dir ??= _folder());
    final saved = dir == null ? null : File('${dir.path}/$name.png');
    if (saved != null && await saved.exists()) {
      try {
        final codec = await ui.instantiateImageCodec(await saved.readAsBytes());
        final frame = await codec.getNextFrame();
        codec.dispose();
        return frame.image;
      } catch (_) {
        // A damaged picture: make it again.
      }
    }
    final source = await opener(path);
    final ui.Image image;
    try {
      image = await source.renderPage(0, width);
    } finally {
      await source.dispose();
    }
    if (saved != null) {
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await saved.parent.create(recursive: true);
        await saved.writeAsBytes(png!.buffer.asUint8List(), flush: true);
      } catch (e) {
        debugPrint('Boarded: could not keep the picture of $path ($e).');
      }
    }
    return image;
  }

  Future<Directory?> _folder() async {
    try {
      return await folder?.call();
    } catch (_) {
      return null; // no place to keep pictures: make them each time
    }
  }

  void dispose() {
    _disposed = true;
    for (final waiting in _waiting.values) {
      waiting.complete(null);
    }
    _waiting.clear();
    for (final image in _memory.values) {
      image.dispose();
    }
    _memory.clear();
  }
}

/// A short name for [text] (64-bit FNV-1a, in hex).
String _fnv(String text) {
  var hash = 0xcbf29ce484222325;
  for (final unit in text.codeUnits) {
    hash = (hash ^ unit) * 0x100000001b3;
  }
  return hash.toUnsigned(64).toRadixString(16);
}
