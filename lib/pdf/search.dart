/// A file name made easy to search: lower case, without its extension, with
/// Arabic letter forms that people type either way made the same (أ إ آ ٱ → ا,
/// ة → ه, ى → ي), Arabic marks and the stretching line left out, and
/// Arabic-Indic digits as 0–9.
String searchKey(String name) {
  final lower = name.toLowerCase().replaceFirst(
    RegExp(r'\.(pdf|pptx|ppsx|potx|pptm)$'),
    '',
  );
  final out = StringBuffer();
  for (final c in lower.runes) {
    if (c == 0x0640 || (c >= 0x064B && c <= 0x0652)) continue;
    out.writeCharCode(switch (c) {
      0x0623 || 0x0625 || 0x0622 || 0x0671 => 0x0627,
      0x0629 => 0x0647,
      0x0649 => 0x064A,
      >= 0x0660 && <= 0x0669 => 0x30 + c - 0x0660,
      >= 0x06F0 && <= 0x06F9 => 0x30 + c - 0x06F0,
      _ => c,
    });
  }
  return out.toString();
}

/// Whether every word of [query] is somewhere in [name].
bool matchesSearch(String name, String query) {
  final key = searchKey(name);
  return searchKey(query)
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .every(key.contains);
}
