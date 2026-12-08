import 'package:xml/xml.dart';

// Office Open XML helpers. Elements are found by their local name, whatever
// prefix a file gives them; attributes in the relationships namespace (r:id,
// r:embed) are told apart from plain ones by their namespace, in both the
// usual (transitional) and the strict spelling.

const relationshipsNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const strictRelationshipsNs =
    'http://purl.oclc.org/ooxml/officeDocument/relationships';

/// The first child element of [e] called [local], if any.
XmlElement? child(XmlElement? e, String local) {
  if (e == null) return null;
  for (final c in e.childElements) {
    if (c.name.local == local) return c;
  }
  return null;
}

/// The child elements of [e] called [local].
Iterable<XmlElement> childrenNamed(XmlElement? e, String local) =>
    e == null ? const [] : e.childElements.where((c) => c.name.local == local);

/// The element at [path] (local names) below [e].
XmlElement? at(XmlElement? e, List<String> path) {
  var here = e;
  for (final local in path) {
    here = child(here, local);
    if (here == null) return null;
  }
  return here;
}

/// Every element called [local] below [e], in document order.
Iterable<XmlElement> descendantsNamed(XmlNode e, String local) =>
    e.descendants.whereType<XmlElement>().where((d) => d.name.local == local);

/// A plain (unprefixed) attribute.
String? attr(XmlElement? e, String local) {
  if (e == null) return null;
  for (final a in e.attributes) {
    if (a.name.local == local && a.name.prefix == null) return a.value;
  }
  return null;
}

/// An attribute in the relationships namespace (`r:id`, `r:embed`, `r:link`).
String? relAttr(XmlElement? e, String local) {
  if (e == null) return null;
  for (final a in e.attributes) {
    if (a.name.local != local) continue;
    final ns = a.name.namespaceUri;
    if (ns == relationshipsNs || ns == strictRelationshipsNs) return a.value;
  }
  return null;
}

/// An integer attribute, or [orElse] when missing or not a number.
int intAttr(XmlElement? e, String local, int orElse) =>
    int.tryParse(attr(e, local) ?? '') ?? orElse;

/// A boolean attribute (`1`, `true`, `on` are true), or [orElse].
bool boolAttr(XmlElement? e, String local, bool orElse) =>
    switch (attr(e, local)) {
      null => orElse,
      '1' || 'true' || 'on' => true,
      _ => false,
    };
