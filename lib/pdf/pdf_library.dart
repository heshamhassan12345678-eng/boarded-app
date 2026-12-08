import 'dart:io';
import 'dart:isolate';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../document/document_source.dart';
import '../storage/settings_store.dart';

/// A PDF or PowerPoint the picker can show.
@immutable
class PdfEntry {
  const PdfEntry(this.path);

  final String path;

  /// PDF, slides, or an old PowerPoint (by the file's extension).
  DocumentKind? get kind => documentKindOf(path);

  String get name {
    final slash = path.replaceAll('\\', '/').lastIndexOf('/');
    return path.substring(slash + 1);
  }

  @override
  bool operator ==(Object other) => other is PdfEntry && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// Where the PDF picker finds PDFs: recently opened ones, the ones on the device,
/// and any file the user chooses.
abstract class PdfLibrary {
  /// Recently opened, newest first (only files that still exist).
  Future<List<PdfEntry>> recent();

  /// Puts [path] first in the recent list.
  Future<void> remember(String path);

  /// PDFs found on the device, newest first.
  Future<List<PdfEntry>> scan();

  /// Opens a file dialog; returns a path that stays readable, or null.
  Future<String?> pickFile();

  /// Android needs "All files access" before it shows every PDF.
  Future<bool> needsAccess();
  Future<void> askForAccess();
}

/// The real one: the app's settings, the device's folders, the system file dialog.
class DevicePdfLibrary implements PdfLibrary {
  DevicePdfLibrary(this._settings);

  final SettingsStore _settings;
  static const _storage = MethodChannel('boarded/storage');
  static const _key = 'recentPdfs';

  @override
  Future<List<PdfEntry>> recent() async {
    final saved = (await _settings.load())[_key];
    final paths = saved is List ? saved.whereType<String>() : const <String>[];
    return [
      for (final p in paths)
        if (File(p).existsSync()) PdfEntry(p),
    ];
  }

  @override
  Future<void> remember(String path) async {
    final values = await _settings.load();
    final old = values[_key];
    values[_key] = [
      path,
      ...(old is List ? old.whereType<String>() : const <String>[])
          .where((p) => p != path)
          .take(19),
    ];
    await _settings.save(values);
  }

  Future<Directory> _library() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/pdfs');

  @override
  Future<List<PdfEntry>> scan() async {
    final roots = <String>[(await _library()).path];
    if (Platform.isAndroid) {
      if (!await needsAccess()) roots.add('/storage/emulated/0');
    } else if (Platform.isIOS) {
      roots.add((await getApplicationDocumentsDirectory()).path);
    } else {
      final home =
          Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
      if (home != null) {
        for (final folder in [
          'Documents',
          'Downloads',
          'Desktop',
          'OneDrive/Documents',
          'OneDrive/Desktop',
        ]) {
          roots.add('$home/$folder');
        }
      }
    }
    final found = await Isolate.run(() => findPdfs(roots));
    return [for (final p in found) PdfEntry(p)];
  }

  @override
  Future<String?> pickFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF and PowerPoint',
          extensions: documentExtensions,
          mimeTypes: [
            'application/pdf',
            'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'application/vnd.openxmlformats-officedocument.presentationml.slideshow',
            'application/vnd.openxmlformats-officedocument.presentationml.template',
            'application/vnd.ms-powerpoint.presentation.macroEnabled.12',
            'application/vnd.ms-powerpoint',
          ],
          uniformTypeIdentifiers: [
            'com.adobe.pdf',
            'org.openxmlformats.presentationml.presentation',
            'org.openxmlformats.presentationml.slideshow',
            'org.openxmlformats.presentationml.template',
            'com.microsoft.powerpoint.ppt',
          ],
        ),
      ],
    );
    if (file == null) return null;
    if (!Platform.isAndroid && !Platform.isIOS) return file.path;
    // Phones and tablets hand over a temporary copy: keep our own.
    final folder = await _library();
    await folder.create(recursive: true);
    var target = File('${folder.path}/${file.name}');
    final bytes = await file.readAsBytes();
    var n = 1;
    final dot = file.name.lastIndexOf('.');
    final base = dot > 0 ? file.name.substring(0, dot) : file.name;
    final ending = dot > 0 ? file.name.substring(dot) : '';
    while (target.existsSync() && target.lengthSync() != bytes.length) {
      target = File('${folder.path}/$base (${n++})$ending');
    }
    if (!target.existsSync()) await target.writeAsBytes(bytes, flush: true);
    return target.path;
  }

  @override
  Future<bool> needsAccess() async {
    if (!Platform.isAndroid) return false;
    try {
      return !(await _storage.invokeMethod<bool>('hasAllFiles') ?? false);
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> askForAccess() async {
    if (Platform.isAndroid) await _storage.invokeMethod<void>('askAllFiles');
  }
}

/// Every PDF and PowerPoint under [roots] (not in hidden folders or Android's
/// app data),
/// newest first, at most [limit]. Runs in a background isolate.
List<String> findPdfs(List<String> roots, {int depth = 6, int limit = 400}) {
  final found = <String, DateTime>{};
  void walk(Directory dir, int level) {
    if (found.length >= limit || level > depth) return;
    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } catch (_) {
      return; // no permission
    }
    for (final e in entries) {
      final name =
          e.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
      if (name.startsWith('.')) continue;
      if (e is Directory) {
        if (level == 0 && name == 'Android') continue;
        walk(e, level + 1);
      } else if (e is File && documentKindOf(name) != null) {
        try {
          found[e.path] = e.lastModifiedSync();
        } catch (_) {}
        if (found.length >= limit) return;
      }
    }
  }

  for (final root in roots) {
    final dir = Directory(root);
    if (dir.existsSync()) walk(dir, 0);
  }
  final paths = found.keys.toList()
    ..sort((a, b) => found[b]!.compareTo(found[a]!));
  return paths;
}

/// A library for tests: fixed entries, no device access.
class MemoryPdfLibrary implements PdfLibrary {
  MemoryPdfLibrary({this.onDevice = const [], this.picked});

  List<String> onDevice;
  final List<String> recentPaths = [];
  String? picked;

  @override
  Future<List<PdfEntry>> recent() async => [
    for (final p in recentPaths) PdfEntry(p),
  ];

  @override
  Future<void> remember(String path) async => recentPaths
    ..remove(path)
    ..insert(0, path);

  @override
  Future<List<PdfEntry>> scan() async => [
    for (final p in onDevice) PdfEntry(p),
  ];

  @override
  Future<String?> pickFile() async => picked;

  @override
  Future<bool> needsAccess() async => false;

  @override
  Future<void> askForAccess() async {}
}
