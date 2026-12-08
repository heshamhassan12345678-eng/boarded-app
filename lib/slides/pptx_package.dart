import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'ooxml.dart';

/// A PowerPoint that cannot be shown, with what to tell the teacher.
class SlideFileException implements Exception {
  const SlideFileException(this.message);

  final String message;

  static const unreadable = SlideFileException(
    'This file could not be read as a PowerPoint.',
  );
  static const passwordProtected = SlideFileException(
    'This PowerPoint is protected with a password. Remove the password in '
    'PowerPoint and try again.',
  );

  @override
  String toString() => message;
}

/// One relationship of a part: [target] is the part path it points to
/// (resolved), or the address itself when [external].
class PptxRel {
  const PptxRel(this.id, this.type, this.target, {this.external = false});

  final String id, type, target;
  final bool external;
}

/// The parts of a `.pptx` (a zip): XML and bytes by path, and each part's
/// relationships. Parts are unpacked and parsed only when asked for.
class PptxPackage {
  PptxPackage._(this._zip);

  final Archive _zip;
  final Map<String, XmlDocument?> _xml = {};
  final Map<String, Map<String, PptxRel>> _rels = {};

  /// The presentation part (`ppt/presentation.xml` in every file seen).
  late final String presentationPart;

  /// Reads [bytes]; throws a [SlideFileException] when they are not a
  /// PowerPoint.
  static PptxPackage read(Uint8List bytes) {
    const ole = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];
    if (bytes.length >= ole.length &&
        Iterable<int>.generate(ole.length).every((i) => bytes[i] == ole[i])) {
      // Office keeps password-protected files in an OLE container.
      throw SlideFileException.passwordProtected;
    }
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw SlideFileException.unreadable;
    }
    final p = PptxPackage._(zip);
    final office = p
        .rels('')
        .values
        .where((r) => r.type.endsWith('/officeDocument'));
    p.presentationPart = office.isEmpty
        ? 'ppt/presentation.xml'
        : office.first.target;
    if (p.xml(p.presentationPart)?.rootElement.name.local != 'presentation') {
      throw SlideFileException.unreadable;
    }
    return p;
  }

  /// The bytes of [part], or null when it is missing or broken.
  Uint8List? bytes(String part) {
    final file = _zip.findFile(part);
    if (file == null || !file.isFile) return null;
    try {
      return file.readBytes();
    } catch (_) {
      return null;
    }
  }

  /// [part] parsed as XML, or null when it is missing or not XML.
  XmlDocument? xml(String part) => _xml.putIfAbsent(part, () {
    final b = bytes(part);
    if (b == null) return null;
    try {
      return XmlDocument.parse(utf8.decode(b, allowMalformed: true));
    } on Exception {
      return null;
    }
  });

  /// The relationships of [part] by id ('' for the package's own).
  Map<String, PptxRel> rels(String part) => _rels.putIfAbsent(part, () {
    final slash = part.lastIndexOf('/');
    final folder = slash < 0 ? '' : part.substring(0, slash + 1);
    final name = part.substring(slash + 1);
    final doc = xml('${folder}_rels/$name.rels');
    if (doc == null) return const {};
    return {
      for (final r in childrenNamed(doc.rootElement, 'Relationship'))
        if (attr(r, 'Id') case final id?)
          id: () {
            final target = attr(r, 'Target') ?? '';
            final external = attr(r, 'TargetMode') == 'External';
            return PptxRel(
              id,
              attr(r, 'Type') ?? '',
              external ? target : resolvePart(folder, target),
              external: external,
            );
          }(),
    };
  });

  /// The part [rel] of [part] points to, if it is in the package.
  String? target(String part, String? rel) {
    if (rel == null) return null;
    final r = rels(part)[rel];
    return r == null || r.external ? null : r.target;
  }
}

/// [target] (relative to [folder], or absolute from the package root when it
/// starts with `/`) as a part path, with `.` and `..` worked out.
String resolvePart(String folder, String target) {
  final path = target.startsWith('/') ? target.substring(1) : folder + target;
  final out = <String>[];
  for (final piece in path.split('/')) {
    if (piece.isEmpty || piece == '.') continue;
    if (piece == '..') {
      if (out.isNotEmpty) out.removeLast();
    } else {
      out.add(Uri.decodeComponent(piece));
    }
  }
  return out.join('/');
}

/// The parts of the slides shown, in order (hidden slides left out).
List<String> slideParts(PptxPackage p) {
  final presentation = p.xml(p.presentationPart)!.rootElement;
  return [
    for (final id in childrenNamed(child(presentation, 'sldIdLst'), 'sldId'))
      if (p.target(p.presentationPart, relAttr(id, 'id')) case final part?)
        if (attr(p.xml(part)?.rootElement, 'show') != '0') part,
  ];
}

/// The slide size in EMU (914400 to the inch); 16:9 when not given.
Size slideSizeEmu(PptxPackage p) {
  final size = child(p.xml(p.presentationPart)!.rootElement, 'sldSz');
  return Size(
    intAttr(size, 'cx', 12192000).toDouble(),
    intAttr(size, 'cy', 6858000).toDouble(),
  );
}
