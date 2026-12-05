import 'dart:collection';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';
import 'pdf_library.dart';
import 'pdf_source.dart';

/// The PDF picker (concept: "shows all PDFs on the device; tile = thumbnail + name"):
/// recent PDFs first, then the ones found on the device, and "Open a PDF..." for
/// any other file.
class PdfPicker extends StatefulWidget {
  const PdfPicker({
    super.key,
    required this.library,
    required this.opener,
    required this.onOpen,
    this.onClose,
  });

  final PdfLibrary library;
  final PdfOpener opener;
  final ValueChanged<String> onOpen;

  /// Back to the board (null in split screen, where the board is beside it).
  final VoidCallback? onClose;

  @override
  State<PdfPicker> createState() => _PdfPickerState();
}

class _PdfPickerState extends State<PdfPicker> {
  List<PdfEntry>? _entries;
  bool _needsAccess = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Coming back from Android's settings after allowing access: look again.
    _lifecycle = AppLifecycleListener(onResume: _load);
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final library = widget.library;
    // A folder that cannot be read must not stop the picker: show what there is.
    Future<T> safely<T>(Future<T> Function() find, T fallback) async {
      try {
        return await find();
      } catch (e) {
        debugPrint('Boarded: looking for PDFs failed ($e).');
        return fallback;
      }
    }

    final recent = await safely(library.recent, const <PdfEntry>[]);
    final needsAccess = await safely(library.needsAccess, false);
    if (!mounted) return;
    setState(() {
      _entries = recent;
      _needsAccess = needsAccess;
    });
    final found = await safely(library.scan, const <PdfEntry>[]);
    if (!mounted) return;
    setState(() => _entries = {...recent, ...found}.toList());
  }

  Future<void> _pickFile() async {
    final path = await widget.library.pickFile();
    if (path != null) widget.onOpen(path);
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return ColoredBox(
      key: const ValueKey('pdf-picker'),
      color: const Color(0xFFF1F3F4),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(84, 16, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Choose a PDF',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF202124),
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('pdf-open-file'),
                    onPressed: _pickFile,
                    icon: const SymbolIcon(
                      'folder',
                      size: 20,
                      color: Colors.white,
                    ),
                    label: const Text('Open a PDF...'),
                  ),
                  if (widget.onClose != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      key: const ValueKey('pdf-picker-close'),
                      tooltip: 'Back to the board',
                      onPressed: widget.onClose,
                      icon: const SymbolIcon('close', color: Color(0xFF202124)),
                    ),
                  ],
                ],
              ),
              if (_needsAccess)
                Card(
                  margin: const EdgeInsets.only(top: 12),
                  child: ListTile(
                    title: const Text('Show every PDF on this device'),
                    subtitle: const Text(
                      'Android asks once: allow Boarded to see all files.',
                    ),
                    trailing: TextButton(
                      key: const ValueKey('pdf-allow-all'),
                      onPressed: widget.library.askForAccess,
                      child: const Text('Allow'),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Expanded(
                child: entries == null
                    ? const SizedBox.shrink()
                    : entries.isEmpty
                    ? const Center(
                        child: Text(
                          'No PDFs found yet. Use "Open a PDF..." to choose one.',
                          style: TextStyle(color: Color(0xFF5F6368)),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 170,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 16,
                              childAspectRatio: 0.66,
                            ),
                        itemCount: entries.length,
                        itemBuilder: (context, i) => _Tile(
                          key: ValueKey('pdf-tile-$i'),
                          entry: entries[i],
                          opener: widget.opener,
                          onTap: () => widget.onOpen(entries[i].path),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.entry,
    required this.opener,
    required this.onTap,
  });

  final PdfEntry entry;
  final PdfOpener opener;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: entry.name,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(color: Color(0x22000000), blurRadius: 6),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: _Thumbnail(path: entry.path, opener: opener),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            entry.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: Color(0xFF202124)),
          ),
        ],
      ),
    ),
  );
}

/// The first page, drawn small once and kept for a while (a few dozen at most).
class _Thumbnail extends StatefulWidget {
  const _Thumbnail({required this.path, required this.opener});

  final String path;
  final PdfOpener opener;

  static final LinkedHashMap<String, ui.Image> _cache = LinkedHashMap();

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  ui.Image? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _image = _Thumbnail._cache[widget.path];
    if (_image == null) _draw();
  }

  Future<void> _draw() async {
    try {
      final source = await widget.opener(widget.path);
      try {
        final image = await source.renderPage(0, 240);
        final cache = _Thumbnail._cache;
        cache[widget.path] = image;
        if (cache.length > 48) cache.remove(cache.keys.first)?.dispose();
        if (mounted) setState(() => _image = image);
      } finally {
        await source.dispose();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => _image != null
      ? RawImage(
          image: _image,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        )
      : Center(
          child: SymbolIcon(
            'pdf',
            size: 36,
            color: _failed
                ? const Color(0xFFE53935)
                : BoardedColors.onPanelMuted,
          ),
        );
}
