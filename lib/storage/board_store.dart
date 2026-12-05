import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../board/board_document.dart';

/// Where the board is kept between runs.
abstract interface class BoardStore {
  /// The saved board, or null when there is none (or it could not be read).
  Future<Map<String, dynamic>?> load();
  Future<void> save(Map<String, dynamic> json);

  /// Moves the saved board out of the way without deleting it, e.g. when it was
  /// made by a newer version of the app, so the next save cannot overwrite it.
  Future<void> setAside();
}

/// Keeps the board as JSON in the app's private data folder.
///
/// Writes go to a temporary file that then replaces the old one, so a crash or a
/// dead battery mid-save never leaves a half-written board. A file that cannot be
/// read is renamed (main.json.broken-<time>) instead of overwritten, so nothing is lost.
class FileBoardStore implements BoardStore {
  FileBoardStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File('${(await _directory()).path}/boards/main.json');

  @override
  Future<Map<String, dynamic>?> load() async {
    final file = await _file();
    if (!await file.exists()) return null;
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is Map<String, dynamic>) return data;
      throw const FormatException('not a JSON object');
    } on FormatException catch (e) {
      final aside =
          '${file.path}.broken-${DateTime.now().millisecondsSinceEpoch}';
      await file.rename(aside);
      debugPrint(
        'Boarded: could not read ${file.path} ($e); kept it as $aside',
      );
      return null;
    }
  }

  @override
  Future<void> setAside() async {
    final file = await _file();
    if (await file.exists()) {
      await file.rename(
        '${file.path}.set-aside-${DateTime.now().millisecondsSinceEpoch}',
      );
    }
  }

  @override
  Future<void> save(Map<String, dynamic> json) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(file.path);
  }
}

/// For tests: keeps the last save in memory.
class MemoryBoardStore implements BoardStore {
  MemoryBoardStore([this.saved]);

  Map<String, dynamic>? saved;
  int saves = 0;
  int setAsideCount = 0;

  @override
  Future<void> setAside() async {
    saved = null;
    setAsideCount++;
  }

  @override
  Future<Map<String, dynamic>?> load() async => saved;

  @override
  Future<void> save(Map<String, dynamic> json) async {
    saved = json;
    saves++;
  }
}

/// Saves the board [delay] after the last edit, and on demand with [flush]
/// (the app calls it when it goes to the background).
class Autosave {
  Autosave(
    this.document,
    this.store, {
    this.delay = const Duration(seconds: 1),
  }) {
    document.edits.addListener(_changed);
  }

  final BoardDocument document;
  final BoardStore store;
  final Duration delay;
  Timer? _timer;
  bool _dirty = false;
  Future<void> _writing = Future.value();

  void _changed() {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(delay, flush);
  }

  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    if (!_dirty) return _writing;
    _dirty = false;
    final json = document.toJson();
    // One write at a time, in order.
    return _writing = _writing.then((_) => store.save(json)).catchError((
      Object e,
    ) {
      _dirty = true; // try again with the next edit or flush
      debugPrint('Boarded: saving failed: $e');
    });
  }

  void dispose() {
    _timer?.cancel();
    document.edits.removeListener(_changed);
  }
}
