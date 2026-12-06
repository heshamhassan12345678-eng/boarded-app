import 'dart:io';

/// The device's memory in bytes, where the system says (Android and Linux:
/// /proc/meminfo); null elsewhere or when it cannot be read.
Future<int?> totalMemoryBytes({String path = '/proc/meminfo'}) async {
  try {
    final text = await File(path).readAsString();
    final kb = RegExp(r'MemTotal:\s+(\d+)\s*kB').firstMatch(text)?.group(1);
    return kb == null ? null : int.parse(kb) * 1024;
  } catch (_) {
    return null;
  }
}

/// How much memory PDF page pictures may use, and how wide a whole page is drawn
/// at most (wider, only the part on screen is drawn).
class PdfBudget {
  const PdfBudget(this.bytes, this.maxFullWidth);

  final int bytes;
  final int maxFullWidth;

  static const int _mb = 1 << 20, _gb = 1 << 30;

  /// When the memory is unknown (iPhone, iPad, Mac, Windows): the middle budget.
  static const PdfBudget unknown = PdfBudget(192 * _mb, 3200);

  static PdfBudget forMemory(int? total) {
    if (total == null) return unknown;
    if (total <= 3 * _gb) return const PdfBudget(96 * _mb, 2048);
    if (total <= 6 * _gb) return unknown;
    return const PdfBudget(320 * _mb, 3200);
  }
}
