import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';
import '../document/document_source.dart';
import 'pdf_library.dart';
import 'search.dart';
import 'thumbnails.dart';

/// The PDF picker (concept: "shows all PDFs on the device; tile = thumbnail + name"):
/// recent PDFs first, then the ones found on the device, and "Open a PDF..." for
/// any other file.
class PdfPicker extends StatefulWidget {
  const PdfPicker({
    super.key,
    required this.library,
    required this.thumbnails,
    required this.onOpen,
    this.onClose,
    this.leftInset = 84,
  });

  final PdfLibrary library;
  final ThumbnailQueue thumbnails;
  final ValueChanged<String> onOpen;

  /// Back to the board (null in split screen, where the board is beside it).
  final VoidCallback? onClose;

  /// Room on the left: wide where the toolbar floats over the chooser.
  final double leftInset;

  @override
  State<PdfPicker> createState() => _PdfPickerState();
}

class _PdfPickerState extends State<PdfPicker> {
  List<PdfEntry>? _entries;
  bool _needsAccess = false;
  late final AppLifecycleListener _lifecycle;
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();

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
    _search.dispose();
    _scroll.dispose();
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
    final query = _search.text.trim();
    final entries = _entries
        ?.where((e) => matchesSearch(e.name, query))
        .toList();
    return ColoredBox(
      key: const ValueKey('pdf-picker'),
      color: const Color(0xFFF1F3F4),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(widget.leftInset, 16, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Choose a PDF or PowerPoint',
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
                    label: const Text('Open a file...'),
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
              const SizedBox(height: 12),
              SizedBox(
                height: 44,
                child: TextField(
                  key: const ValueKey('pdf-search'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(color: Color(0xFF202124)),
                  decoration: InputDecoration(
                    hintText: 'Search by name',
                    prefixIcon: const Padding(
                      padding: EdgeInsets.all(10),
                      child: SymbolIcon(
                        'search',
                        size: 20,
                        color: Color(0xFF5F6368),
                      ),
                    ),
                    suffixIcon: query.isEmpty && _search.text.isEmpty
                        ? null
                        : IconButton(
                            key: const ValueKey('pdf-search-clear'),
                            tooltip: 'Clear',
                            onPressed: () => setState(_search.clear),
                            icon: const SymbolIcon(
                              'close',
                              size: 20,
                              color: Color(0xFF5F6368),
                            ),
                          ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (_needsAccess)
                Card(
                  margin: const EdgeInsets.only(top: 12),
                  child: ListTile(
                    title: const Text(
                      'Show every PDF and PowerPoint on this device',
                    ),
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
                    ? Center(
                        child: Text(
                          query.isEmpty
                              ? 'Nothing found yet. Use "Open a file..." to choose a PDF or '
                                    'PowerPoint.'
                              : 'No files match "$query"',
                          style: const TextStyle(color: Color(0xFF5F6368)),
                        ),
                      )
                    : Scrollbar(
                        controller: _scroll,
                        thumbVisibility: true,
                        interactive: true,
                        thickness: 10,
                        radius: const Radius.circular(5),
                        child: ScrollConfiguration(
                          // One scroll bar on computers too, not two.
                          behavior: ScrollConfiguration.of(context)
                              .copyWith(scrollbars: false),
                          child: GridView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.only(
                              bottom: 24,
                              right: 16,
                            ),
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
                              thumbnails: widget.thumbnails,
                              onTap: () => widget.onOpen(entries[i].path),
                            ),
                          ),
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
    required this.thumbnails,
    required this.onTap,
  });

  final PdfEntry entry;
  final ThumbnailQueue thumbnails;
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
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Keyed by file: after a search, a tile shows its own
                    // picture. An old .ppt has none to show.
                    if (entry.kind == DocumentKind.oldPowerPoint)
                      const Center(
                        child: SymbolIcon(
                          'pdf',
                          size: 36,
                          color: BoardedColors.onPanelMuted,
                        ),
                      )
                    else
                      _Thumbnail(
                        key: ValueKey(entry.path),
                        path: entry.path,
                        queue: thumbnails,
                      ),
                    Positioned(
                      left: 6,
                      top: 6,
                      child: _Badge(entry.kind == DocumentKind.pdf),
                    ),
                  ],
                ),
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

/// PDF or PPT, on a tile's corner.
class _Badge extends StatelessWidget {
  const _Badge(this.pdf);

  final bool pdf;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: pdf ? const Color(0xFFD93025) : const Color(0xFFC55A11),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      child: Text(
        pdf ? 'PDF' : 'PPT',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// The first page, drawn small (see [ThumbnailQueue]).
class _Thumbnail extends StatefulWidget {
  const _Thumbnail({super.key, required this.path, required this.queue});

  final String path;
  final ThumbnailQueue queue;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  ui.Image? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final image = await widget.queue.request(widget.path);
    if (!mounted) {
      image?.dispose();
      return;
    }
    setState(() {
      _image = image;
      _failed = image == null;
    });
  }

  @override
  void dispose() {
    // Scrolled away before its turn: no need to open that PDF.
    if (_image == null) widget.queue.cancel(widget.path);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _image != null
      ? RawImage(
          image: _image,
          // A page fills the tile from its top; a wide slide shows whole,
          // across the tile's middle.
          fit: _image!.width > _image!.height ? BoxFit.fitWidth : BoxFit.cover,
          alignment: _image!.width > _image!.height
              ? Alignment.center
              : Alignment.topCenter,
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
