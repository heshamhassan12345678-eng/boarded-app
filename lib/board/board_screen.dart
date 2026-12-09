import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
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
import '../drawing/page_content.dart';
import '../drawing/zoom_pan.dart';
import '../geometry/geometry_panel.dart';
import '../geometry/geometry_tool.dart';
import '../geometry/geometry_tools.dart';
import '../pdf/pdf_library.dart';
import '../pdf/device_memory.dart';
import '../pdf/pdf_notes_store.dart';
import '../pdf/thumbnails.dart';
import '../pdf/pdf_pane.dart';
import '../pdf/pdf_picker.dart';
import '../pdf/pdf_session.dart';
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
import '../health/health.dart';
import 'actions_menu.dart';
import 'background_panel.dart';
import 'board_document.dart';
import 'page_switcher.dart';
import '../document/document_source.dart';
import '../document/open_document.dart';
import '../slides/pptx_package.dart';
import '../slides/slide_pane.dart';
import '../slides/slide_session.dart';

/// The main board (concept: "First: Main Board").
class BoardScreen extends StatefulWidget {
  const BoardScreen({
    super.key,
    required this.store,
    this.exitApp,
    this.settings,
    this.speedMeter,
    this.images,
    this.pickImage,
    this.pdfLibrary,
    this.pdfOpener,
    this.pdfNotes,
    this.random,
    this.health,
  });

  /// Where the board is loaded from and autosaved to.
  final BoardStore store;

  /// Closes the app on computers; by default asks the system to quit.
  final Future<void> Function()? exitApp;

  /// Settings kept between sessions (the class list); settings.json by default.
  final SettingsStore? settings;

  /// Whether frame times are drawn over the app ("Show speed" in the menu).
  final ValueNotifier<bool>? speedMeter;

  /// Pictures on the board; the app's data folder by default.
  final ImageLibrary? images;

  /// Asks the user for a picture; the gallery or a file dialog by default.
  final Future<PickedImage?> Function()? pickImage;

  /// PDF mode: where PDFs are found, how they are opened, where notes on them go.
  final PdfLibrary? pdfLibrary;
  final DocumentOpener? pdfOpener;
  final PdfNotesStore? pdfNotes;

  /// The dice and the name picker; a new random one by default.
  final math.Random? random;

  /// The black box: what the app does is noted in it; "Crash report" in the
  /// actions menu copies it.
  final Health? health;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

/// The board alone, a PDF alone, or both side by side.
enum _Mode { board, pdf, split }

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

  /// "Page background" (from the 3-dot menu) is open beside the toolbar.
  bool _backgroundOpen = false;

  late final SettingsStore _settings = widget.settings ?? FileSettingsStore();
  late final ImageLibrary _images =
      widget.images ?? ImageLibrary(_imagesFolder);
  final _edits = EditRequests();

  /// Open floating windows (calculator, timer...) and where they are; the last is on top.
  final Map<MoreTool, Offset> _windows = {};
  Size _screenSize = Size.zero;

  // --- PDF mode and split screen ---------------------------------------------

  _Mode _mode = _Mode.board;

  /// Split screen: the board's side, and the share of the width it takes.
  bool _boardLeft = true;
  double _split = 0.5;

  /// The open PDF (null: the picker shows).
  OpenDocument? _pdf;
  final _pdfSelection = Selection();
  final _pdfEdits = EditRequests();

  /// The PDF side was touched last: undo, zoom, keys and new notes go there.
  bool _pdfActive = false;
  Rect _boardRect = Rect.zero, _pdfRect = Rect.zero;

  late final PdfLibrary _pdfLibrary =
      widget.pdfLibrary ?? DevicePdfLibrary(_settings);
  late final PdfNotesStore _pdfNotes = widget.pdfNotes ?? FilePdfNotesStore();
  DocumentOpener get _pdfOpener => widget.pdfOpener ?? openDocument;

  /// The open PDF's pane (to turn its pages from the keyboard).
  final GlobalKey<PdfPaneState> _pdfPane = GlobalKey();

  /// The open PowerPoint's pane (to turn its slides from the keyboard).
  final GlobalKey<SlidePaneState> _slidePane = GlobalKey();

  /// The PDF picker's first-page pictures, one PDF at a time, kept on disk.
  late final ThumbnailQueue _thumbnails = ThumbnailQueue(
    opener: _pdfOpener,
    folder: () async => Directory(
      '${(await getApplicationSupportDirectory()).path}/pdf-thumbnails',
    ),
  );

  bool get _onPdf => _pdfActive && _pdf != null && _mode != _Mode.board;
  PageContent get _content =>
      _onPdf ? _pdf!.content : _document.currentPage.content;
  ZoomPan get _viewport =>
      _onPdf ? _pdf!.viewport : _document.currentPage.viewport;
  Selection get _activeSelection => _onPdf ? _pdfSelection : _selection;
  EditRequests get _activeEdits => _onPdf ? _pdfEdits : _edits;

  /// The side that was touched last, in screen coordinates.
  Rect get _activeRect => _onPdf ? _pdfRect : _boardRect;

  void _touched({required bool pdf}) {
    _closePanels();
    if (_pdfActive != pdf) setState(() => _pdfActive = pdf);
  }

  /// How much memory PDF pages may use on this device (read when the board opens).
  PdfBudget _pdfBudget = PdfBudget.unknown;

  /// Opens a PDF or a PowerPoint (an old .ppt only gets told what to do).
  Future<void> _openPdf(String path) async {
    final kind = documentKindOf(path);
    try {
      if (kind == DocumentKind.oldPowerPoint) {
        throw const OldPowerPointException();
      }
      final OpenDocument session = kind == DocumentKind.slides
          ? await SlideSession.open(
              path,
              opener: _pdfOpener,
              notes: _pdfNotes,
              budget: _pdfBudget,
            )
          : await PdfSession.open(
              path,
              opener: _pdfOpener,
              notes: _pdfNotes,
              budget: _pdfBudget,
            );
      widget.health?.event('opened ${kind?.name ?? 'file'}');
      await _pdfLibrary.remember(path);
      if (!mounted) {
        await session.close();
        return;
      }
      if (session is PdfSession && !session.restoredView) {
        PdfPane.fitWidth(session, _pdfRect.width);
      }
      final old = _pdf;
      old?.pageChanges.removeListener(_pageChanged);
      session.pageChanges.addListener(_pageChanged);
      setState(() {
        _pdf = session;
        _pdfActive = true;
      });
      await old?.close();
      if (session is SlideSession) await _slidesNotice();
    } catch (e) {
      debugPrint('Boarded: could not open $path ($e).');
      widget.health?.event('could not open ${kind?.name ?? 'file'}: $e');
      if (!mounted) return;
      final message = switch (e) {
        OldPowerPointException(:final message) => message,
        SlideFileException(:final message) => message,
        _ when kind == DocumentKind.slides =>
          'That PowerPoint could not be opened.',
        _ => 'That PDF could not be opened.',
      };
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Says once, the first time a PowerPoint is opened, that Boarded's own
  /// slide reader is experimental.
  Future<void> _slidesNotice() async {
    final values = await _settings.load();
    if (values['slidesNoticeSeen'] == true || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('slides-notice'),
        title: const Text('PowerPoint in Boarded'),
        content: const Text(
          'Boarded draws the slides itself. This is experimental: some slides '
          'may not look exactly as in PowerPoint. Animations, video and sound '
          'are not shown.',
        ),
        actions: [
          FilledButton(
            key: const ValueKey('slides-notice-ok'),
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    await _settings.save({...await _settings.load(), 'slidesNoticeSeen': true});
  }

  /// A PowerPoint turned to another slide: its notes are now in front.
  void _pageChanged() {
    if (mounted) setState(() {});
  }

  /// Saves the notes and goes back to the picker.
  Future<void> _closePdf() async {
    final old = _pdf;
    if (old == null) return;
    _setClean(false);
    old.pageChanges.removeListener(_pageChanged);
    setState(() {
      _pdf = null;
      _pdfActive = false;
    });
    await old.close();
  }

  /// The clean slide show: every button hidden (but the one that brings them
  /// back), the pen chosen; a tap on the slide goes to the next one. Only
  /// for slides filling the screen.
  bool _clean = false;

  bool get _cleanNow => _clean && _mode == _Mode.pdf && _pdf is SlideSession;

  void _setClean(bool on) {
    if (_clean == on) return;
    widget.health?.event('slides buttons ${on ? 'hidden' : 'shown'}');
    if (on) {
      _tools.choose(Tool.pen); // in the colour and size used last
      _pdfSelection.clear();
    }
    setState(() {
      _clean = on;
      _panel = null;
      _backgroundOpen = false;
    });
    // On phones and tablets the system's own bars go too (a swipe from the
    // edge brings them back for a moment).
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.manual,
        overlays: on ? null : SystemUiOverlay.values,
      );
    }
  }

  void _setMode(_Mode mode, {bool? boardLeft}) {
    _scaffold.currentState?.closeEndDrawer();
    _setClean(false);
    widget.health?.event(
      'mode ${mode.name}'
      '${mode == _Mode.split ? ' board ${(boardLeft ?? _boardLeft) ? 'left' : 'right'}' : ''}',
    );
    if (mode == _Mode.board) _closePdf();
    setState(() {
      _mode = mode;
      if (boardLeft != null) _boardLeft = boardLeft;
      _pdfActive = mode == _Mode.pdf;
      _panel = null;
      _backgroundOpen = false;
    });
  }

  List<BoardAction> get _actions {
    final splitLeft = BoardAction(
      key: 'action-split-left',
      icon: 'split',
      title: 'Split screen: board on the left',
      subtitle: 'A PDF or PowerPoint on the right',
      onTap: () => _setMode(_Mode.split, boardLeft: true),
    );
    final splitRight = BoardAction(
      key: 'action-split-right',
      icon: 'split',
      title: 'Split screen: board on the right',
      subtitle: 'A PDF or PowerPoint on the left',
      mirrored: true,
      onTap: () => _setMode(_Mode.split, boardLeft: false),
    );
    final board = BoardAction(
      key: 'action-board',
      icon: 'board',
      title: _mode == _Mode.split ? 'Board only' : 'Back to the board',
      subtitle: 'Notes on PDFs and slides are kept',
      onTap: () => _setMode(_Mode.board),
    );
    final pdfMode = BoardAction(
      key: 'action-pdf-mode',
      icon: 'pdf',
      title: _mode == _Mode.split
          ? 'PDF & PowerPoint only'
          : 'PDF & PowerPoint',
      subtitle: 'Open a PDF or slides and write on them',
      onTap: () => _setMode(_Mode.pdf),
    );
    final other = BoardAction(
      key: 'action-pdf-other',
      icon: 'folder',
      title: 'Another file',
      subtitle: 'Back to the PDF & PowerPoint picker',
      onTap: () {
        _scaffold.currentState?.closeEndDrawer();
        _closePanels();
        _closePdf();
      },
    );
    final speed = BoardAction(
      key: 'action-show-speed',
      icon: 'speed',
      title: (widget.speedMeter?.value ?? false) ? 'Hide speed' : 'Show speed',
      subtitle: 'Frame times, to check for lag',
      onTap: _toggleSpeed,
    );
    final report = BoardAction(
      key: 'action-crash-report',
      icon: 'report',
      title: 'Crash report',
      subtitle: 'If Boarded froze or closed: copy what it saw',
      onTap: _openCrashReport,
    );
    return switch (_mode) {
      _Mode.board => [pdfMode, splitLeft, splitRight, speed, report],
      _Mode.pdf => [
        board,
        splitLeft,
        splitRight,
        if (_pdf != null) other,
        speed,
        report,
      ],
      _Mode.split => [
        board,
        pdfMode,
        BoardAction(
          key: 'action-split-swap',
          icon: 'swap',
          title: 'Swap sides',
          subtitle: 'Board and PDF change places',
          onTap: () => _setMode(_Mode.split, boardLeft: !_boardLeft),
        ),
        if (_pdf != null) other,
        speed,
        report,
      ],
    };
  }

  Future<void> _toggleSpeed() async {
    final meter = widget.speedMeter;
    if (meter == null) return;
    setState(() => meter.value = !meter.value);
    try {
      final values = await _settings.load();
      await _settings.save({...values, 'showSpeed': meter.value});
    } catch (e) {
      debugPrint('Boarded: could not keep the speed setting ($e).');
    }
  }

  /// Boarded froze, crashed or met errors last time: offer the report.
  void _troubleNotice() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('trouble-notice'),
          duration: const Duration(seconds: 12),
          content: const Text('Boarded froze or closed last time.'),
          action: SnackBarAction(
            label: 'Copy crash report',
            onPressed: _copyCrashReport,
          ),
        ),
      );
  }

  Future<void> _copyCrashReport() async {
    final health = widget.health;
    if (health == null) return;
    final text = await health.report();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Crash report copied. Paste it in a message to send it.',
          ),
        ),
      );
  }

  Future<void> _openCrashReport() async {
    _scaffold.currentState?.closeEndDrawer();
    final health = widget.health;
    final native = health?.native;
    var safe = await native?.safeGraphics();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          key: const ValueKey('crash-report'),
          title: const Text('Crash report'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  health == null
                      ? 'The crash log is not running.'
                      : health.last.troubled
                      ? 'Last time: ${health.last.problems.join(' ')}'
                      : 'Last time nothing went wrong that Boarded noticed.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'The report has your device, what Boarded did in the last '
                  'two sessions and any errors. It has no drawings or files.',
                  style: TextStyle(color: BoardedColors.onPanelMuted),
                ),
                if (native != null && native.canSwitchGraphics && safe != null)
                  SwitchListTile(
                    key: const ValueKey('safe-graphics'),
                    contentPadding: EdgeInsets.zero,
                    value: safe!,
                    title: const Text('Safe graphics'),
                    subtitle: const Text(
                      'Older, simpler drawing for boards that freeze. '
                      'Starts when Boarded opens again.',
                    ),
                    onChanged: (on) async {
                      await native.setSafeGraphics(on);
                      health?.event(
                        'safe graphics ${on ? 'on' : 'off'} (next start)',
                      );
                      setDialog(() => safe = on);
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            if (health != null)
              FilledButton(
                key: const ValueKey('copy-crash-report'),
                onPressed: () {
                  Navigator.pop(context);
                  _copyCrashReport();
                },
                child: const Text('Copy crash report'),
              ),
          ],
        ),
      ),
    );
  }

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
        await _pdf?.flush();
        return AppExitResponse.exit;
      },
    );
    _tools.addListener(_toolsChanged);
    _load();
    if (widget.health?.last.troubled ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _troubleNotice());
    }
    _settings.load().then((values) {
      if (mounted && values['showSpeed'] == true) {
        widget.speedMeter?.value = true;
      }
    }, onError: (Object _) {});
    totalMemoryBytes().then((total) => _pdfBudget = PdfBudget.forMemory(total));
  }

  bool _eyedropperHint = false;

  /// Any panel can start the eyedropper: close the panels so the board is in view.
  Tool? _loggedTool;

  void _toolsChanged() {
    if (_tools.tool != _loggedTool) {
      _loggedTool = _tools.tool;
      widget.health?.event('tool ${_tools.tool.name}');
    }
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

  void _flush() {
    _autosave?.flush();
    _pdf?.flush();
  }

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
    _pdf?.close();
    _pdfSelection.dispose();
    _pdfEdits.dispose();
    _thumbnails.dispose();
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
    Tool.ruler,
  };

  /// Exit (computers): save, then quit.
  Future<void> _exit() async {
    await _autosave?.flush();
    await _pdf?.flush();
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
        (at.dx + delta.dx).clamp(-200, math.max(0, _screenSize.width - 100)),
        (at.dy + delta.dy).clamp(0, math.max(0, _screenSize.height - 56)),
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
    MoreTool.picker => NamePickerWindow(
      settings: _settings,
      random: widget.random,
    ),
    MoreTool.dice => DiceWindow(random: widget.random),
    MoreTool.note || MoreTool.image => const SizedBox.shrink(),
  };

  /// A sticky note in the middle of what is on screen, ready to type in.
  void _addNote() {
    final content = _content, view = _viewport;
    final side = 220 / view.scale;
    final note = NoteItem(
      rect: Rect.fromCenter(
        center: view.toPage(_activeRect.size.center(Offset.zero)),
        width: side,
        height: side,
      ),
      text: '',
      color: _tools.noteColor,
    );
    content.add(note);
    _activeEdits.edit(note);
  }

  /// A picture from the gallery or a file, in the middle of the screen and
  /// selected, so it can be moved and resized straight away.
  Future<void> _insertImage() async {
    final content = _content, view = _viewport, selection = _activeSelection;
    final area = _activeRect.size;
    try {
      final picked = await (widget.pickImage ?? pickImageFromDevice)();
      if (picked == null || !mounted) return;
      final image = await boardImageFrom(picked);
      final size = await ImageLibrary.sizeOf(image.bytes);
      final id = await _images.add(image.bytes, image.type);
      if (!mounted || size.isEmpty) return;
      final longest = math.max(size.width, size.height);
      final fit = math.min(area.width, area.height) * 0.6;
      // Big pictures fit 60% of the screen; small ones show at least 160 px.
      final shown =
          (longest > fit ? fit : math.max(longest, 160.0)) / view.scale;
      final k = shown / longest;
      final item = ImageItem(
        rect: Rect.fromCenter(
          center: view.toPage(area.center(Offset.zero)),
          width: size.width * k,
          height: size.height * k,
        ),
        imageId: id,
      );
      content.add(item);
      _tools.choose(Tool.select);
      selection.set([item]);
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
    // The shapes tool needs a shape, the ruler a geometry tool: their panels
    // open straight away.
    setState(
      () => _panel = tool == Tool.shapes || tool == Tool.ruler ? tool : null,
    );
    if (!tool.ready) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${tool.label} arrives in a later beta.')),
        );
    }
  }

  void _closePanels() {
    if (_panel != null || _backgroundOpen) {
      setState(() {
        _panel = null;
        _backgroundOpen = false;
      });
    }
  }

  void _openBackground() => setState(() {
    _panel = null;
    _backgroundOpen = true;
  });

  void _useBackgroundOnEveryPage() {
    _document.useBackgroundOnEveryPage();
    final n = _document.pageCount;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            n == 1
                ? 'There is one page; new pages take this background too.'
                : 'Background used on all $n pages.',
          ),
        ),
      );
  }

  Widget? _panelFor(Tool tool) => switch (tool) {
    Tool.pen || Tool.marker => InkPanel(tool: tool, tools: _tools),
    Tool.eraser => EraserPanel(tools: _tools, onChosen: _closePanels),
    Tool.select => SelectPanel(tools: _tools, onChosen: _closePanels),
    Tool.shapes => ShapePanel(tools: _tools, onChosen: _closePanels),
    Tool.arrow => ArrowPanel(tools: _tools),
    Tool.text => TextPanel(tools: _tools),
    Tool.ruler => GeometryPanel(
      tools: _activeGeometry,
      onToggle: _toggleGeometry,
    ),
    Tool.hand => null,
    Tool.more => MorePanel(
      onOpen: _openMoreTool,
      onExit: isDesktop ? _exit : null,
      onBackground: _mode == _Mode.pdf ? null : _openBackground,
    ),
  };

  /// The geometry tools lying on each board page (kept while the app runs).
  final Expando<GeometryTools> _geometry = Expando('geometry tools');

  GeometryTools _boardGeometry(BoardPage page) => _geometry[page] ??=
      GeometryTools(unitsPerCm: GeometryTools.boardUnitsPerCm);

  /// The geometry tools lying on each PDF, by its fingerprint, so a PDF
  /// opened again in the same session finds them where they were.
  final Map<String, GeometryTools> _pdfGeometry = {};

  GeometryTools _pdfGeometryOf(OpenDocument session) =>
      _pdfGeometry[session.id] ??= GeometryTools(
        // PDF pages and slides both lie 1000 units wide.
        unitsPerCm: pdfUnitsPerCm(session.source.pageSizes, 1000),
      );

  /// The tools of the side touched last.
  GeometryTools get _activeGeometry =>
      _onPdf ? _pdfGeometryOf(_pdf!) : _boardGeometry(_document.currentPage);

  /// Lays [kind] in the middle of the visible page, or takes it away.
  void _toggleGeometry(GeometryKind kind) {
    final middle = _viewport.toPage(_activeRect.size.center(Offset.zero));
    _activeGeometry.toggle(kind, middle);
  }

  void _undo() => _content.undo();

  static final Map<LogicalKeyboardKey, int> _slideKeys = {
    LogicalKeyboardKey.pageDown: 1,
    LogicalKeyboardKey.arrowDown: 1,
    LogicalKeyboardKey.arrowRight: 1,
    LogicalKeyboardKey.space: 1,
    LogicalKeyboardKey.pageUp: -1,
    LogicalKeyboardKey.arrowUp: -1,
    LogicalKeyboardKey.arrowLeft: -1,
  };

  static final Map<LogicalKeyboardKey, int> _pageKeys = {
    LogicalKeyboardKey.pageDown: 1,
    LogicalKeyboardKey.arrowDown: 1,
    LogicalKeyboardKey.pageUp: -1,
    LogicalKeyboardKey.arrowUp: -1,
  };

  /// Board shortcuts: Ctrl/Cmd+Z undo, Ctrl/Cmd+Shift+Z or Ctrl+Y redo, Delete or
  /// Backspace delete the selection, Ctrl/Cmd+D duplicate it. While a text box has
  /// the keyboard, keys belong to it (Backspace types, Ctrl+Z undoes typing).
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // Full PDF mode before a PDF is chosen: the board is hidden, so undo,
    // delete and the like would change what nobody sees.
    if (_mode == _Mode.pdf && _pdf == null) return KeyEventResult.ignored;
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
    if (_cleanNow && key == LogicalKeyboardKey.escape) {
      action = () => _setClean(false); // Esc ends the show, as in PowerPoint
    } else if (command && key == LogicalKeyboardKey.keyZ) {
      action = keys.isShiftPressed ? _redo : _undo;
    } else if (keys.isControlPressed && key == LogicalKeyboardKey.keyY) {
      action = _redo;
    } else if (command && key == LogicalKeyboardKey.keyD) {
      action = _duplicateSelection;
    } else if (!command &&
        (key == LogicalKeyboardKey.delete ||
            key == LogicalKeyboardKey.backspace)) {
      action = _deleteSelection;
    } else if (!command && _onPdf && _pdf is SlideSession) {
      // Arrows, Page Up/Down and Space (and slide clickers) turn the slides.
      final by = _slideKeys[key];
      if (by != null) action = () => _slidePane.currentState?.turnSlide(by);
    } else if (!command && _onPdf && _pageKeys.containsKey(key)) {
      // Page keys (and slide clickers, which send them) turn the PDF's pages.
      action = () => _pdfPane.currentState?.turnPage(_pageKeys[key]!);
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  void _deleteSelection() => _activeSelection.deleteFrom(_content);
  void _duplicateSelection() => _activeSelection.duplicateIn(
    _content,
    const Offset(24, 24) / _viewport.scale,
  );
  void _redo() => _content.redo();

  /// Asks, then deletes everything on [content] (the side touched last) as one
  /// undo step.
  Future<void> _clearAll(PageContent content) async {
    _closePanels();
    final pdf = _onPdf && identical(content, _pdf?.content);
    final what = !pdf
        ? 'Delete everything on this page?'
        : _pdf is SlideSession
        ? 'Delete all notes on this slide?'
        : 'Delete all notes on this PDF?';
    if (!await confirmClearAll(context, question: what) || !mounted) return;
    (pdf ? _pdfSelection : _selection).clear();
    content.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffold,
      backgroundColor: BoardedColors.board,
      endDrawer: ActionsDrawer(
        actions: _actions,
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

  Widget _boardPane() {
    final page = _document.currentPage;
    return IgnorePointer(
      ignoring: !_loaded,
      child: DrawingSurface(
        key: ObjectKey(page),
        content: page.content,
        viewport: page.viewport,
        tools: _tools,
        onTouched: () => _touched(pdf: false),
        selection: _selection,
        images: _images,
        edits: _edits,
        background: page.background,
        geometry: _boardGeometry(page),
      ),
    );
  }

  Widget _pdfSide() {
    final session = _pdf;
    if (session == null) {
      return PdfPicker(
        // Room for the toolbar only where it floats over the chooser.
        leftInset: _mode == _Mode.split && _pdfRect.left < 1 ? 84 : 24,
        library: _pdfLibrary,
        thumbnails: _thumbnails,
        onOpen: _openPdf,
        onClose: _mode == _Mode.pdf ? () => _setMode(_Mode.board) : null,
      );
    }
    if (session is SlideSession) {
      return SlidePane(
        key: _slidePane,
        session: session,
        tools: _tools,
        selection: _pdfSelection,
        edits: _pdfEdits,
        images: _images,
        onTouched: () => _touched(pdf: true),
        besidePills: _pdfRect.left < 1 && _pdfRect.width < 560,
        geometry: _pdfGeometryOf(session),
        clean: _cleanNow,
        // Split screen keeps its buttons: the board beside needs them.
        onToggleClean: _mode == _Mode.pdf ? () => _setClean(!_clean) : null,
        onEndShow: () => _setClean(false),
      );
    }
    return PdfPane(
      key: _pdfPane,
      session: session as PdfSession,
      tools: _tools,
      selection: _pdfSelection,
      edits: _pdfEdits,
      images: _images,
      onTouched: () => _touched(pdf: true),
      besidePills: _pdfRect.left < 1 && _pdfRect.width < 560,
      besideHandle: _pdfRect.right >= _screenSize.width - 1,
      geometry: _pdfGeometryOf(session),
    );
  }

  /// The board, the PDF, or both with a divider between them.
  Widget _panes(Size size) {
    final full = Offset.zero & size;
    switch (_mode) {
      case _Mode.board:
        _boardRect = full;
        return _boardPane();
      case _Mode.pdf:
        _pdfRect = full;
        return _pdfSide();
      case _Mode.split:
        const divider = 14.0;
        final room = math.max(1.0, size.width - divider);
        final leftWidth = (room * _split).roundToDouble();
        final left = Rect.fromLTWH(0, 0, leftWidth, size.height);
        final right = Rect.fromLTRB(
          leftWidth + divider,
          0,
          size.width,
          size.height,
        );
        _boardRect = _boardLeft ? left : right;
        _pdfRect = _boardLeft ? right : left;
        return Row(
          children: [
            SizedBox(
              width: left.width,
              child: _boardLeft ? _boardPane() : _pdfSide(),
            ),
            SplitDivider(
              width: divider,
              // From the latest split: several moves can come before a rebuild.
              onDrag: (dx) =>
                  setState(() => _split = (_split + dx / room).clamp(0.2, 0.8)),
            ),
            SizedBox(
              width: right.width,
              child: _boardLeft ? _pdfSide() : _boardPane(),
            ),
          ],
        );
    }
  }

  Widget _board(Size size) {
    _screenSize = size;
    final panes = _panes(size);
    final content = _content, view = _viewport;
    final boardShown = _mode != _Mode.pdf;
    final clean = _cleanNow;
    // PDF mode before a PDF is chosen: nothing to draw on, so no tools (they
    // come with the PDF). Split screen keeps them for the board. The clean
    // slide show hides them all.
    final toolsShown = (boardShown || _pdf != null) && !clean;
    return Stack(
      children: [
        Positioned.fill(child: panes),
        if (toolsShown)
          Positioned(
            left: 12,
            top: 12,
            bottom: 76, // keep clear of the zoom and undo/redo pills
            child: Center(
              child: Toolbar(
                tools: _tools,
                onTap: _toolTapped,
                links: _links,
                openPanel: _panel,
              ),
            ),
          ),
        if (toolsShown)
          Positioned(
            left: 12,
            bottom: 12,
            child: Row(
              children: [
                // Slides always fill their part of the screen: no zoom.
                if (!(_onPdf && _pdf is SlideSession)) ...[
                  ListenableBuilder(
                    listenable: view,
                    builder: (context, _) => ZoomPill(
                      zoom: view.scale,
                      onReset: () => switch (_onPdf ? _pdf : null) {
                        final SlideSession s => s.fit(),
                        final PdfSession s => PdfPane.fitWidth(
                          s,
                          _pdfRect.width,
                        ),
                        _ => view.resetZoom(
                          _boardRect.size.center(Offset.zero),
                        ),
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                ListenableBuilder(
                  listenable: content,
                  builder: (context, _) => UndoRedoPill(
                    onUndo: content.canUndo ? content.undo : null,
                    onRedo: content.canRedo ? content.redo : null,
                    onClearAll: content.items.isEmpty
                        ? null
                        : () => _clearAll(content),
                  ),
                ),
              ],
            ),
          ),
        if (boardShown)
          Positioned(
            right: size.width - _boardRect.right + 12,
            bottom: 12,
            child: PageSwitcher(document: _document),
          ),
        if (!clean)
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
        // Page background: beside the toolbar, in the middle of the screen
        // (it is tall: it scrolls when the screen is short).
        if (_backgroundOpen && boardShown)
          Positioned(
            left: 12 + Toolbar.width + 14,
            top: 12,
            bottom: 12,
            child: Align(
              alignment: Alignment.centerLeft,
              child: KeyedSubtree(
                key: const ValueKey('panel-background'),
                child: BackgroundPanel(
                  page: _document.currentPage.background,
                  tools: _tools,
                  onEveryPage: _useBackgroundOnEveryPage,
                ),
              ),
            ),
          ),
        // Tool panels and the 3-dot menu open above any floating window.
        if (_panel case final tool? when toolsShown && _panelFor(tool) != null)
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
