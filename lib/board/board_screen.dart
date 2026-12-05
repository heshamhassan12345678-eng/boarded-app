import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/items.dart';
import '../more/calculator_window.dart';
import '../more/dice_window.dart';
import '../more/floating_window.dart';
import '../more/insert_image.dart';
import '../more/name_picker_window.dart';
import '../more/timer_window.dart';
import '../storage/settings_store.dart';
import '../drawing/selection.dart';
import '../storage/board_store.dart';
import '../theme.dart';
import '../tools/eraser_panel.dart';
import '../tools/panels/ink_panel.dart';
import '../tools/panels/shape_panels.dart';
import '../tools/panels/text_panel.dart';
import '../tools/panels/more_panel.dart';
import '../tools/more_tools.dart';
import '../platform.dart';
import '../tools/tool.dart';
import '../tools/toolbar.dart';
import '../widgets/controls.dart';
import 'actions_menu.dart';
import 'board_document.dart';
import 'page_switcher.dart';

/// The main board (concept: "First: Main Board").
class BoardScreen extends StatefulWidget {
  const BoardScreen({
    super.key,
    required this.store,
    this.exitApp,
    this.settings,
    this.images,
    this.pickImage,
  });

  /// Where the board is loaded from and autosaved to.
  final BoardStore store;

  /// Closes the app on computers; by default asks the system to quit.
  final Future<void> Function()? exitApp;

  /// Settings kept between sessions (the class list); settings.json by default.
  final SettingsStore? settings;

  /// Pictures on the board; the app's data folder by default.
  final ImageLibrary? images;

  /// Asks the user for a picture; the gallery or a file dialog by default.
  final Future<PickedImage?> Function()? pickImage;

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

  late final SettingsStore _settings = widget.settings ?? FileSettingsStore();
  late final ImageLibrary _images =
      widget.images ?? ImageLibrary(_imagesFolder);
  final _edits = EditRequests();

  /// Open floating windows (calculator, timer...) and where they are; the last is on top.
  final Map<MoreTool, Offset> _windows = {};
  Size _boardSize = Size.zero;

  static Future<Directory> _imagesFolder() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/boards/images',
  );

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
    _tools.addListener(_toolsChanged);
    _load();
  }

  bool _eyedropperHint = false;

  /// Any panel can start the eyedropper: close the panels so the board is in view.
  void _toolsChanged() {
    final waiting = _tools.eyedropper != null;
    if (waiting && !_eyedropperHint) {
      _closePanels();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Tap the board to pick a color.')),
        );
    }
    _eyedropperHint = waiting;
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
    _edits.dispose();
    if (widget.images == null) _images.dispose();
    super.dispose();
  }

  /// Tools whose settings open when the chosen tool is tapped again.
  static const _panelTools = {
    Tool.select,
    Tool.text,
    Tool.pen,
    Tool.marker,
    Tool.eraser,
    Tool.arrow,
    Tool.shapes,
  };

  /// Exit (computers): save, then quit.
  Future<void> _exit() async {
    await _autosave?.flush();
    final exit = widget.exitApp;
    if (exit != null) {
      await exit();
    } else {
      await ServicesBinding.instance.exitApplication(AppExitType.required);
    }
  }

  void _openMoreTool(MoreTool tool) {
    _closePanels();
    switch (tool) {
      case MoreTool.note:
        _addNote();
      case MoreTool.image:
        _insertImage();
      default:
        // Opening an open window brings it to the front.
        setState(() => _windows[tool] = _windows.remove(tool) ?? _windowSpot());
    }
  }

  /// Where a new window goes: beside the toolbar, each one a little lower.
  Offset _windowSpot() {
    final n = _windows.length.toDouble();
    return Offset(96 + 28 * n, 24 + 28 * n);
  }

  void _moveWindow(MoreTool tool, Offset delta) {
    final at = _windows[tool];
    if (at == null) return;
    setState(
      () => _windows[tool] = Offset(
        (at.dx + delta.dx).clamp(-200, math.max(0, _boardSize.width - 100)),
        (at.dy + delta.dy).clamp(0, math.max(0, _boardSize.height - 56)),
      ),
    );
  }

  void _raiseWindow(MoreTool tool) {
    if (_windows.keys.last == tool) return;
    setState(() => _windows[tool] = _windows.remove(tool)!);
  }

  Widget _windowBody(MoreTool tool) => switch (tool) {
    MoreTool.calculator => const CalculatorWindow(),
    MoreTool.timer => const TimerWindow(),
    MoreTool.stopwatch => const StopwatchWindow(),
    MoreTool.picker => NamePickerWindow(settings: _settings),
    MoreTool.dice => const DiceWindow(),
    MoreTool.note || MoreTool.image => const SizedBox.shrink(),
  };

  /// A sticky note in the middle of what is on screen, ready to type in.
  void _addNote() {
    final page = _document.currentPage;
    final side = 220 / page.viewport.scale;
    final note = NoteItem(
      rect: Rect.fromCenter(
        center: page.viewport.toPage(_boardSize.center(Offset.zero)),
        width: side,
        height: side,
      ),
      text: '',
      color: _tools.noteColor,
    );
    page.content.add(note);
    _edits.edit(note);
  }

  /// A picture from the gallery or a file, in the middle of the screen and
  /// selected, so it can be moved and resized straight away.
  Future<void> _insertImage() async {
    final page = _document.currentPage;
    try {
      final picked = await (widget.pickImage ?? pickImageFromDevice)();
      if (picked == null || !mounted) return;
      final image = await boardImageFrom(picked);
      final size = await ImageLibrary.sizeOf(image.bytes);
      final id = await _images.add(image.bytes, image.type);
      if (!mounted || size.isEmpty) return;
      final view = page.viewport;
      final longest = math.max(size.width, size.height);
      final fit = math.min(_boardSize.width, _boardSize.height) * 0.6;
      // Big pictures fit 60% of the screen; small ones show at least 160 px.
      final shown =
          (longest > fit ? fit : math.max(longest, 160.0)) / view.scale;
      final k = shown / longest;
      final item = ImageItem(
        rect: Rect.fromCenter(
          center: view.toPage(_boardSize.center(Offset.zero)),
          width: size.width * k,
          height: size.height * k,
        ),
        imageId: id,
      );
      page.content.add(item);
      _tools.choose(Tool.select);
      _selection.set([item]);
    } catch (e) {
      debugPrint('Boarded: could not insert the picture ($e).');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('That picture could not be opened.')),
        );
    }
  }

  void _toolTapped(Tool tool) {
    if (tool == Tool.more) {
      // A menu, not a drawing tool: the chosen tool stays.
      setState(() => _panel = _panel == Tool.more ? null : Tool.more);
      return;
    }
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

  Widget? _panelFor(Tool tool) => switch (tool) {
    Tool.pen || Tool.marker => InkPanel(tool: tool, tools: _tools),
    Tool.eraser => EraserPanel(tools: _tools, onChosen: _closePanels),
    Tool.select => SelectPanel(tools: _tools, onChosen: _closePanels),
    Tool.shapes => ShapePanel(tools: _tools, onChosen: _closePanels),
    Tool.arrow => ArrowPanel(tools: _tools),
    Tool.text => TextPanel(tools: _tools),
    Tool.more => MorePanel(
      onOpen: _openMoreTool,
      onExit: isDesktop ? _exit : null,
    ),
    _ => null,
  };

  void _openPdfMode() {
    Navigator.of(context).pop(); // close the actions menu
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PDF mode arrives in the next beta.')),
    );
  }

  void _undo() => _document.currentPage.content.undo();

  /// Board shortcuts: Ctrl/Cmd+Z undo, Ctrl/Cmd+Shift+Z or Ctrl+Y redo, Delete or
  /// Backspace delete the selection, Ctrl/Cmd+D duplicate it. While a text box has
  /// the keyboard, keys belong to it (Backspace types, Ctrl+Z undoes typing).
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus != null &&
        (focus.widget is EditableText ||
            focus.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final command = keys.isControlPressed || keys.isMetaPressed;
    final key = event.logicalKey;
    void Function()? action;
    if (command && key == LogicalKeyboardKey.keyZ) {
      action = keys.isShiftPressed ? _redo : _undo;
    } else if (keys.isControlPressed && key == LogicalKeyboardKey.keyY) {
      action = _redo;
    } else if (command && key == LogicalKeyboardKey.keyD) {
      action = _duplicateSelection;
    } else if (!command &&
        (key == LogicalKeyboardKey.delete ||
            key == LogicalKeyboardKey.backspace)) {
      action = _deleteSelection;
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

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
      endDrawer: ActionsDrawer(
        onPdfMode: _openPdfMode,
        onExit: isDesktop ? _exit : null,
      ),
      // The right edge is for drawing; the grey handle opens the menu.
      drawerEdgeDragWidth: 0,
      body: SafeArea(
        child: Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: LayoutBuilder(
            builder: (context, box) => ListenableBuilder(
              listenable: _document,
              builder: (context, _) => _board(box.biggest),
            ),
          ),
        ),
      ),
    );
  }

  Widget _board(Size size) {
    _boardSize = size;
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
              images: _images,
              edits: _edits,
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
        for (final MapEntry(key: tool, value: at) in _windows.entries)
          Positioned(
            key: ValueKey('window-${tool.name}'),
            left: at.dx,
            top: at.dy,
            child: Listener(
              onPointerDown: (_) => _raiseWindow(tool),
              child: ConstrainedBox(
                // Small screens: the window shrinks to fit rather than being cut off.
                constraints: BoxConstraints(
                  maxWidth: math.max(200, size.width - 16),
                  maxHeight: math.max(200, size.height - 16),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: FloatingWindow(
                    tool: tool,
                    onDrag: (delta) => _moveWindow(tool, delta),
                    onClose: () => setState(() => _windows.remove(tool)),
                    child: _windowBody(tool),
                  ),
                ),
              ),
            ),
          ),
        // Tool panels and the 3-dot menu open above any floating window.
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
      ],
    );
  }
}
