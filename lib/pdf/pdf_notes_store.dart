import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Notes written on PDFs, one file per PDF (by the PDF's fingerprint).
abstract class PdfNotesStore {
  Future<Map<String, dynamic>?> load(String id);
  Future<void> save(String id, Map<String, dynamic> json);

  /// Saves notes already turned into JSON text.
  Future<void> saveText(String id, String text);
}

class FilePdfNotesStore implements PdfNotesStore {
  FilePdfNotesStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file(String id) async =>
      File('${(await _directory()).path}/pdf-notes/$id.json');

  @override
  Future<Map<String, dynamic>?> load(String id) async {
    final file = await _file(id);
    if (!await file.exists()) return null;
    try {
      final json = jsonDecode(await file.readAsString());
      return json is Map<String, dynamic> ? json : null;
    } catch (e) {
      // Damaged: keep it aside rather than write over it.
      await file.rename(
        '${file.path}.broken-${DateTime.now().millisecondsSinceEpoch}',
      );
      return null;
    }
  }

  @override
  Future<void> save(String id, Map<String, dynamic> json) =>
      saveText(id, jsonEncode(json));

  @override
  Future<void> saveText(String id, String text) async {
    final file = await _file(id);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(file.path);
  }
}

class MemoryPdfNotesStore implements PdfNotesStore {
  final Map<String, Map<String, dynamic>> saved = {};

  @override
  Future<Map<String, dynamic>?> load(String id) async => saved[id] == null
      ? null
      : jsonDecode(jsonEncode(saved[id])) as Map<String, dynamic>;

  @override
  Future<void> save(String id, Map<String, dynamic> json) async =>
      saved[id] = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

  @override
  Future<void> saveText(String id, String text) async =>
      saved[id] = jsonDecode(text) as Map<String, dynamic>;
}

/// A short id for a PDF from its contents (size and the first 256 KB), so its
/// notes come back wherever the file is opened from.
Future<String> pdfFingerprint(String path) async {
  final file = File(path);
  final length = await file.length();
  final raf = await file.open();
  try {
    final head = await raf.read(256 * 1024);
    var h = 0xcbf29ce484222325; // 64-bit FNV-1a
    for (final b in head) {
      h = (h ^ b) * 0x100000001b3;
    }
    String half(int v) => (v & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
    return '${half(h >> 32)}${half(h)}-${length.toRadixString(16)}';
  } finally {
    await raf.close();
  }
}
