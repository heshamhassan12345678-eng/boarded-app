import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/drawing_surface.dart';
import '../drawing/selection.dart';
import '../storage/board_store.dart';
import '../theme.dart';
import '../tools/eraser_panel.dart';
import '../tools/panels/ink_panel.dart';
import '../tools/panels/shape_panels.dart';
import '../tools/tool.dart';
import '../tools/toolbar.dart';
import '../widgets/controls.dart';
import 'actions_menu.dart';
import 'board_document.dart';
import 'page_switcher.dart';

/// The main board (concept: "First: Main Board").
class BoardScreen extends StatefulWidget {
  const BoardScreen({super.key, required this.store});

  /// Where the board is loaded from and autosaved to.
  final BoardStore store;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _tools = ToolController();
  final _selection = Selection();
  final _links = {for (final tool in Tool.values) tool: LayerLink()};
  BoardDocument _document = BoardDocument();
  Autosave? _autosave;
  late final AppLifecycleListener _lifecycle;
  bool _loaded = false;

  /// The tool whose panel is open beside the toolbar, if any.
  Tool? _panel;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Save before the system may stop the app (Android, iOS) or on desktop exit.
      onHide: _flush,
      onPause: _flush,
      onDetach: _flush,
      onExitRequested: () async {
        await _autosave?.flush();
        return AppExitResponse.exit;
      },
    );
    _load();
  }

  void _flush() => _autosave?.flush();

  Future<void> _load() async {
    BoardDocument? loaded;
    var canSave = true;
    try {
      final json = await widget.store.load();
      if (json != null) loaded = BoardDocument.fromJson(json);
    } catch (e) {
      // Unreadable, damaged or saved by a newer version: keep the old file, start fresh.
      debugPrint('Boarded: the saved board could not be opened ($e).');
      try {
        await widget.store.setAside();
      } catch (e) {
        // It cannot even be moved: do not save over it this session.
        debugPrint(
          'Boarded: could not set the old board aside ($e); not saving.',
        );
        canSave = false;
      }
    }
    if (!mounted) {
      loaded?.dispose();
      return;
    }
    setState(() {
      if (loaded != null) {
        _document.dispose();
        _document = loaded;
      }
      _loaded = true;
    });
    if (canSave) {
      _autosave = Autosave(_document, widget.store);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 10),
          content: Text(
            'Boarded could not open its saved board. To keep it safe, '
            'this session will not be saved.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _autosave?.flush();
    _autosave?.dispose();
    _document.dispose();
    _tools.dispose();
    _selection.dispose();
    super.dispose();
  }

  /// Tools whose settings open when the chosen tool is tapped again.
  static const _panelTools = {
    Tool.select,
    Tool.pen,
    Tool.marker,
    Tool.eraser,
    Tool.arrow,
    Tool.shapes,
  };

  void _toolTapped(Tool tool) {
    if (_tools.tool == tool && _panelTools.contains(tool)) {
      setState(() => _panel = _panel == tool ? null : tool);
      return;
    }
    _tools.choose(tool);
    // The shapes tool needs a shape: its grid opens straight away.
    setState(() => _panel = tool == Tool.shapes ? Tool.shapes : null);
    if (!tool.ready) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${tool.label} arrives in a later beta.')),
        );
    }
  }

  void _closePanels() {
    if (_panel != null) setState(() => _panel = null);
  }

  void _startEyedropper() {
    _closePanels();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Tap the board to pick a color.')),
      );
  }

  Widget? _panelFor(Tool tool) => switch (tool) {
    Tool.pen || Tool.marker => InkPanel(
      tool: tool,
      tools: _tools,
      onEyedropper: _startEyedropper,
    ),
    Tool.eraser => EraserPanel(tools: _tools, onChosen: _closePanels),
    Tool.select => SelectPanel(tools: _tools, onChosen: _closePanels),
    Tool.shapes => ShapePanel(tools: _tools, onChosen: _closePanels),
    Tool.arrow => ArrowPanel(tools: _tools),
    _ => null,
  };

  void _openPdfMode() {
    Navigator.of(context).pop(); // close the actions menu
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PDF mode arrives in the next beta.')),
    );
  }

  void _undo() => _document.currentPage.content.undo();
  void _deleteSelection() =>
      _selection.deleteFrom(_document.currentPage.content);
  void _duplicateSelection() => _selection.duplicateIn(
    _document.currentPage.content,
    const Offset(24, 24) / _document.currentPage.viewport.scale,
  );
  void _redo() => _document.currentPage.content.redo();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffold,
      backgroundColor: BoardedColors.board,
      endDrawer: ActionsDrawer(onPdfMode: _openPdfMode),
      // The right edge is for drawing; the grey handle opens the menu.
      drawerEdgeDragWidth: 0,
      body: SafeArea(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                _undo,
            const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _undo,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: true,
              shift: true,
            ): _redo,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              meta: true,
              shift: true,
            ): _redo,
            const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                _redo,
            const SingleActivator(LogicalKeyboardKey.delete): _deleteSelection,
            const SingleActivator(LogicalKeyboardKey.backspace):
                _deleteSelection,
            const SingleActivator(LogicalKeyboardKey.keyD, control: true):
                _duplicateSelection,
            const SingleActivator(LogicalKeyboardKey.keyD, meta: true):
                _duplicateSelection,
          },
          child: Focus(
            autofocus: true,
            child: LayoutBuilder(
              builder: (context, box) => ListenableBuilder(
                listenable: _document,
                builder: (context, _) => _board(box.biggest),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _board(Size size) {
    final page = _document.currentPage;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_loaded,
            child: DrawingSurface(
              key: ObjectKey(page),
              content: page.content,
              viewport: page.viewport,
              tools: _tools,
              onTouched: _closePanels,
              selection: _selection,
            ),
          ),
        ),
        Positioned(
          left: 12,
          top: 12,
          bottom: 76, // keep clear of the zoom and undo/redo pills
          child: Center(
            child: Toolbar(tools: _tools, onTap: _toolTapped, links: _links),
          ),
        ),
        if (_panel case final tool? when _panelFor(tool) != null)
          Positioned(
            left: 0,
            top: 0,
            child: CompositedTransformFollower(
              link: _links[tool]!,
              targetAnchor: Alignment.centerRight,
              followerAnchor: Alignment.centerLeft,
              offset: const Offset(14, 0),
              child: KeyedSubtree(
                key: ValueKey('panel-${tool.name}'),
                child: _panelFor(tool)!,
              ),
            ),
          ),
        Positioned(
          left: 12,
          bottom: 12,
          child: Row(
            children: [
              ListenableBuilder(
                listenable: page.viewport,
                builder: (context, _) => ZoomPill(
                  zoom: page.viewport.scale,
                  onReset: () =>
                      page.viewport.resetZoom(size.center(Offset.zero)),
                ),
              ),
              const SizedBox(width: 10),
              ListenableBuilder(
                listenable: page.content,
                builder: (context, _) => UndoRedoPill(
                  onUndo: page.content.canUndo ? page.content.undo : null,
                  onRedo: page.content.canRedo ? page.content.redo : null,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: PageSwitcher(document: _document),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          child: Center(
            child: ActionsHandle(
              onOpen: () => _scaffold.currentState!.openEndDrawer(),
            ),
          ),
        ),
      ],
    );
  }
}
