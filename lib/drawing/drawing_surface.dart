import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../geometry/geometry_gestures.dart';
import '../geometry/geometry_painter.dart';
import '../geometry/geometry_tools.dart';
import '../theme.dart';
import '../tools/panels/item_style_panel.dart';
import '../tools/panels/panel_parts.dart';
import '../tools/tool.dart';
import '../widgets/controls.dart';
import 'colour_sampler.dart';
import 'erasers.dart';
import 'geometry.dart';
import 'page_content.dart';
import 'selection.dart';
import 'items.dart';
import 'lasso_cut.dart';
import 'live_stroke.dart';
import 'edit_requests.dart';
import 'image_library.dart';
import 'ink_chunks.dart';
import 'ink_snapshot.dart';
import 'item_painter.dart';
import 'zoom_pan.dart';

/// A page you can draw on: pen, highlighter, the three erasers, and moving and
/// zooming. It is the same widget for the board and (later) for PDF pages, so the
/// one toolbar works on both sides of the split screen.
///
/// Input:
///  * one finger, a stylus or the left mouse button use the chosen tool;
///  * two fingers zoom and move (the first finger's line is dropped);
///  * once a stylus has been used, fingers only move and zoom (palm rejection),
///    and touches are ignored while the stylus is down;
///  * the back of a stylus erases whole strokes;
///  * right or middle mouse button, the mouse wheel and trackpads move; Ctrl or
///    Cmd + wheel zooms.
class DrawingSurface extends StatefulWidget {
  const DrawingSurface({
    super.key,
    required this.content,
    required this.viewport,
    required this.tools,
    this.images,
    this.onTouched,
    this.selection,
    this.edits,
    this.background,
    this.geometry,
    this.onTap,
  });

  final PageContent content;
  final ZoomPan viewport;
  final ToolController tools;

  /// Pictures on the page; null when the page has none to show.
  final ImageLibrary? images;

  /// Called when a pointer goes down on the surface (e.g. to close open panels).
  final VoidCallback? onTouched;

  /// What the select tool has chosen; the surface makes its own when not given.
  final Selection? selection;

  /// Requests to start typing in an item on this page (a new sticky note).
  final EditRequests? edits;

  /// Drawn under everything, with the same zoom and scroll (a PDF's pages).
  final SurfaceBackground? background;

  /// The geometry tools lying on this page (ruler, protractor...), if any.
  final GeometryTools? geometry;

  /// A quick tap (one pointer, down and up within [tapTime] without moving):
  /// the page may use it (turn a slide, follow a link). True when it did; the
  /// tool then does nothing with it (no dot from the pen).
  final bool Function(Offset screen)? onTap;

  /// Longer than this, a touch is not a tap.
  static const Duration tapTime = Duration(milliseconds: 400);

  @override
  State<DrawingSurface> createState() => _DrawingSurfaceState();
}

class _DrawingSurfaceState extends State<DrawingSurface> {
  final Map<int, Offset> _touches = {};
  int? _stylusDown;
  bool _stylusSeen = false;
  _Action? _action;
  int? _actionPointer;
  _Pinch? _pinch;
  bool _waitForAllUp = false;
  double _panZoomScale = 1;
  final _Live _live = _Live();
  final InkChunks _ink = InkChunks();
  final InkSnapshot _snapshot = InkSnapshot();
  final _PaperPicture _paper = _PaperPicture();
  Selection? _ownSelection;

  ZoomPan get _view => widget.viewport;
  _TextSession? _editing;
  final TextEditingController _text = TextEditingController();
  final FocusNode _textFocus = FocusNode(debugLabel: 'board text');

  Selection get _selection =>
      widget.selection ?? (_ownSelection ??= Selection());

  @override
  void initState() {
    super.initState();
    widget.content.addListener(_contentChanged);
    widget.viewport.addListener(_snapshot.viewChanged);
    widget.viewport.addListener(_paperViewChanged);
    widget.background?.addListener(_paper.changed);
    widget.tools.addListener(_toolsChanged);
    widget.edits?.addListener(_editRequested);
  }

  void _editRequested() {
    final item = widget.edits?.take();
    if (item != null && widget.content.items.any((i) => identical(i, item))) {
      _startEditing(item: item);
    }
  }

  @override
  void didUpdateWidget(DrawingSurface old) {
    super.didUpdateWidget(old);
    if (old.content != widget.content ||
        old.viewport != widget.viewport ||
        old.geometry != widget.geometry) {
      _hold?.cancel();
      _hold = null;
    }
    if (old.content != widget.content || old.viewport != widget.viewport) {
      _cancelAction();
      _selection.clear();
    }
    if (old.content != widget.content) {
      old.content.removeListener(_contentChanged);
      widget.content.addListener(_contentChanged);
      _snapshot.contentChanged(widget.content.items);
    }
    if (old.viewport != widget.viewport) {
      old.viewport.removeListener(_snapshot.viewChanged);
      widget.viewport.addListener(_snapshot.viewChanged);
      _snapshot.viewChanged();
      old.viewport.removeListener(_paperViewChanged);
      widget.viewport.addListener(_paperViewChanged);
      _paperViewChanged();
    }
    if (old.background != widget.background) {
      old.background?.removeListener(_paper.changed);
      widget.background?.addListener(_paper.changed);
      _paper.changed();
    }
    if (old.tools != widget.tools) {
      old.tools.removeListener(_toolsChanged);
      widget.tools.addListener(_toolsChanged);
    }
    if (old.edits != widget.edits) {
      old.edits?.removeListener(_editRequested);
      widget.edits?.addListener(_editRequested);
    }
  }

  @override
  void dispose() {
    // A line along a tool, or a tool being moved, ends with its page: its
    // length or angle label must not stay behind on that page's tools.
    _hold?.cancel();
    _hold = null;
    _cancelAction();
    widget.content.removeListener(_contentChanged);
    widget.viewport.removeListener(_snapshot.viewChanged);
    widget.viewport.removeListener(_paperViewChanged);
    widget.background?.removeListener(_paper.changed);
    widget.tools.removeListener(_toolsChanged);
    widget.edits?.removeListener(_editRequested);
    _live.dispose();
    _ink.dispose();
    _snapshot.dispose();
    _paper.snapshot.dispose();
    _ownSelection?.dispose();
    _text.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  /// Only paper shown as a picture while moving needs to know: its picture is
  /// drawn sharp again once the page stops. Other paper (light paper, PDF
  /// pages) is drawn on every frame, so stopping changes nothing.
  void _paperViewChanged() {
    if (widget.background?.pictureWhileMoving ?? false) {
      _paper.snapshot.viewChanged();
    }
  }

  /// Undo, erasing and the like can take selected items away.
  void _contentChanged() {
    _snapshot.contentChanged(widget.content.items);
    if (_action is! _TransformAction) _selection.keepOnly(widget.content.items);
  }

  /// The tool when the tool settings last changed.
  late Tool _lastTool = widget.tools.tool;

  void _toolsChanged() {
    final tool = widget.tools.tool, toolChanged = tool != _lastTool;
    _lastTool = tool;
    if (tool != Tool.select) _selection.clear();
    final editing = _editing;
    if (editing != null) {
      // Choosing another drawing tool ends the typing; other settings do not.
      if (toolChanged && tool != Tool.text && tool != Tool.select) {
        _finishEditing();
      } else if (editing.original is! NoteItem &&
          editing.style != widget.tools.textStyle) {
        setState(
          () => editing.style = widget.tools.textStyle,
        ); // the text panel changed
      }
    }
  }

  // --- Typing: new text, editing text and sticky notes ------------------------

  /// Starts typing at [page] (new text), or in [item] (existing text or a note).
  void _startEditing({Offset? page, BoardItem? item}) {
    _finishEditing();
    _selection.clear();
    final before = widget.content.items;
    final TextItemStyle style;
    final String initial;
    final Offset anchor;
    switch (item) {
      case TextItem():
        style = item.style;
        initial = item.text;
        anchor = item.position;
        widget.tools.textStyle = item.style;
      case NoteItem():
        style = widget.tools.textStyle;
        initial = item.text;
        anchor = item.rect.topLeft;
      default:
        style = widget.tools.textStyle;
        initial = '';
        anchor = page!;
    }
    if (item != null) {
      // Hide the original while it is being edited.
      widget.content.preview([
        for (final i in before)
          if (!identical(i, item)) i,
      ]);
    }
    _text.text = initial;
    setState(
      () => _editing = _TextSession(
        before: before,
        original: item,
        anchor: anchor,
        style: style,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing != null) _textFocus.requestFocus();
    });
  }

  /// Puts the typed text on the page (one undo step); empty text adds nothing.
  void _finishEditing() {
    final session = _editing;
    if (session == null) return;
    final text = _text.text.trimRight();
    final original = session.original;
    final BoardItem? result = switch (original) {
      NoteItem() => original.copyWith(text: text, color: session.noteColor),
      _ when text.isEmpty => null,
      TextItem() => original.copyWith(text: text, style: session.style),
      _ => TextItem(position: session.anchor, text: text, style: session.style),
    };
    final unchanged = switch (original) {
      TextItem() => original.text == text && original.style == session.style,
      NoteItem() =>
        original.text == text && original.color == session.noteColor,
      _ => result == null,
    };
    if (unchanged) {
      widget.content.preview(session.before);
    } else {
      final next = [
        for (final i in session.before)
          if (!identical(i, original)) i else ?result,
        if (original == null && result != null) result,
      ];
      widget.content
        ..preview(next)
        ..commit(session.before);
    }
    _textFocus.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    setState(() => _editing = null);
  }

  /// The text item or note under [page], top-most first.
  BoardItem? _textAt(Offset page) {
    final items = widget.content.items;
    for (var i = items.length - 1; i >= 0; i--) {
      final item = items[i];
      if ((item is TextItem || item is NoteItem) &&
          item.bounds.inflate(6 / _view.scale).contains(page)) {
        return item;
      }
    }
    return null;
  }

  static double _pressure(PointerEvent e) {
    final range = e.pressureMax - e.pressureMin;
    if (range <= 0) return 0.5;
    return ((e.pressure - e.pressureMin) / range).clamp(0.0, 1.0);
  }

  // A pointer that may turn out to be a tap (see DrawingSurface.onTap).
  int? _tapPointer;
  Offset _tapStart = Offset.zero;
  Duration _tapStamp = Duration.zero;

  void _down(PointerDownEvent e) {
    widget.onTouched?.call();
    // Only a pointer that goes down alone can be a tap; a second one down
    // (a pinch) means the first was not one either.
    _tapPointer =
        widget.onTap != null &&
            _touches.isEmpty &&
            _actionPointer == null &&
            _hold == null &&
            _editing == null &&
            widget.tools.eyedropper == null &&
            e.kind != PointerDeviceKind.invertedStylus &&
            (e.kind != PointerDeviceKind.mouse ||
                e.buttons & kPrimaryButton != 0)
        ? e.pointer
        : null;
    _tapStart = e.localPosition;
    _tapStamp = e.timeStamp;
    final eyedropper = widget.tools.eyedropper;
    if (eyedropper != null) {
      _pickColour(e.localPosition, eyedropper);
      return;
    }
    if (_editing != null) {
      _finishEditing();
      return;
    }
    final touch = _isTouch(e.kind);
    if (touch && _stylusDown != null) return; // a palm while writing
    if (!touch && e.kind != PointerDeviceKind.mouse) {
      _stylusSeen = true;
      _stylusDown = e.pointer;
    }
    final geometry = widget.geometry;
    if (geometry != null && !geometry.isEmpty && _geometryDown(e, geometry)) {
      _tapPointer = null; // the geometry tools have it
      return;
    }
    switch (e.kind) {
      case PointerDeviceKind.stylus || PointerDeviceKind.invertedStylus:
        _stylusSeen = true;
        _stylusDown = e.pointer;
        _endPinch();
        _cancelAction();
        _start(e, eraser: e.kind == PointerDeviceKind.invertedStylus);
      case PointerDeviceKind.mouse:
        if (e.buttons & kPrimaryButton != 0) {
          _start(e);
        } else {
          _begin(e.pointer, _PanAction(this, e.localPosition));
        }
      default: // touch and anything touch-like
        _touches[e.pointer] = e.localPosition;
        if (_touches.length == 2) {
          _cancelAction();
          _pinch = _Pinch(_touches.keys.toList(), _touches);
        } else if (_touches.length == 1 && !_waitForAllUp) {
          if (_stylusSeen) {
            _begin(e.pointer, _PanAction(this, e.localPosition));
          } else {
            _start(e);
          }
        }
    }
  }

  static bool _isTouch(PointerDeviceKind kind) => switch (kind) {
    PointerDeviceKind.stylus ||
    PointerDeviceKind.invertedStylus ||
    PointerDeviceKind.mouse => false,
    _ => true,
  };

  /// A tool held by a pointer: sliding, or turning with a second finger. It is
  /// apart from [_action], so a finger can hold the ruler while the pen draws.
  GeometryGesture? _hold;

  /// The ink the geometry tools draw with now: the highlighter's when it is
  /// the chosen tool, otherwise the pen's.
  InkChoice get _geometryInk {
    final t = widget.tools;
    return t.tool == Tool.marker
        ? (
            kind: StrokeKind.highlighter,
            colour: t.markerColor,
            width: t.markerWidth,
          )
        : (kind: StrokeKind.pen, colour: t.penColor, width: t.penWidth);
  }

  /// A pointer went down on the geometry tools: true when they took it.
  bool _geometryDown(PointerDownEvent e, GeometryTools geometry) {
    if (e.kind == PointerDeviceKind.mouse && e.buttons & kPrimaryButton == 0) {
      return false; // other mouse buttons move the board
    }
    final touch = _isTouch(e.kind);
    final tool = widget.tools.tool;
    // Something chosen with the select tool, lying under a tool: inside its
    // frame (and on its resize handle) the selection moves, not the tool.
    if (tool == Tool.select &&
        _hold == null &&
        _onSelection(e.localPosition) != null) {
      return false;
    }
    final mayDraw =
        (tool == Tool.pen || tool == Tool.marker) &&
        e.kind != PointerDeviceKind.invertedStylus &&
        (!touch || !_stylusSeen);
    final hold = _hold;
    final hit = hitTest(geometry, _view, e.localPosition, mayDraw: mayDraw);
    if (hold != null && touch && hit is! DrawHit) {
      // A second finger: it turns the held tool, or it is ignored (no pinch
      // while a tool is held).
      if (hit is RemoveHit) geometry.remove(hit.kind);
      hold.addPointer(e.pointer, e.localPosition);
      return true;
    }
    switch (hit) {
      case null:
        return false;
      case RemoveHit(:final kind):
        geometry.remove(kind);
        return true;
      case MoveHit():
        if (hold == null) {
          _hold = GeometryGesture(
            geometry,
            _view,
            hit,
            e.pointer,
            e.localPosition,
            ink: _geometryInk,
            byTouch: touch,
          );
        }
        return true;
      case DrawHit() || CompassOpenHit() || CompassTurnHit():
        if (!touch) _endPinch();
        _cancelAction();
        final gesture = GeometryGesture(
          geometry,
          _view,
          hit,
          e.pointer,
          e.localPosition,
          ink: _geometryInk,
          byTouch: touch,
        );
        _begin(e.pointer, _GeometryAction(this, gesture, e.pointer));
        // A finger drawing along a tool counts as a touch: a second finger
        // pinches, as when drawing freely.
        if (touch) _touches[e.pointer] = e.localPosition;
        return true;
    }
  }

  /// Eyedropper: the colour under (or nearest to) the tap goes to [apply] and
  /// joins the custom colours.
  Future<void> _pickColour(Offset screen, ValueChanged<Color> apply) async {
    widget.tools.cancelEyedropper();
    final colour = await sampleColour(
      widget.content.items,
      _view.toPage(screen),
      radius: 6 / _view.scale,
      images: widget.images,
      background: widget.background?.paper ?? const Color(0xFFFFFFFF),
    );
    widget.tools.addCustomColour(colour);
    apply(colour);
  }

  // --- Restyling the selection --------------------------------------------------

  /// The Style popup beside the selection is open.
  bool _styleOpen = false;

  /// The page before the restyle in progress (a slider still moving).
  List<BoardItem>? _styleBefore;

  /// Applies [change] to the selected items; [done] records one undo step.
  void _restyle(BoardItem Function(BoardItem item) change, bool done) {
    final content = widget.content;
    _styleBefore ??= _selection.cutBefore(content) ?? content.items;
    _selection.keepCut();
    final chosen = _selection.items;
    final changed = <BoardItem>[];
    final next = [
      for (final i in content.items)
        if (chosen.contains(i)) (changed..add(change(i))).last else i,
    ];
    _selection.set(changed);
    content.preview(next);
    if (done) {
      content.commit(_styleBefore!);
      _styleBefore = null;
    }
  }

  void _start(PointerDownEvent e, {bool eraser = false}) {
    final tools = widget.tools;
    final stylus = e.kind == PointerDeviceKind.stylus;
    final _Action action = switch (eraser ? Tool.eraser : tools.tool) {
      Tool.pen => _StrokeAction(
        this,
        StrokeKind.pen,
        tools.penColor,
        tools.penWidth,
        stylus,
      ),
      Tool.marker => _StrokeAction(
        this,
        StrokeKind.highlighter,
        tools.markerColor,
        tools.markerWidth,
        false,
      ),
      Tool.eraser => _EraseAction(
        this,
        eraser ? EraserMode.part : tools.eraserMode,
      ),
      Tool.shapes => _ShapeAction(this, _shapeMaker(tools), tapSize: 120),
      Tool.arrow => _ShapeAction(
        this,
        (a, b) => LineItem(
          a: a,
          b: b,
          color: tools.arrowColor,
          width: tools.arrowWidth,
          start: tools.arrowStart,
          end: tools.arrowEnd,
          line: tools.arrowLine,
        ),
      ),
      Tool.select => _selectAction(e.localPosition),
      Tool.text => _TextTapAction(this, e.localPosition),
      // The hand (and a tool that only opens a panel) moves the board.
      _ => _PanAction(this, e.localPosition),
    };
    _begin(e.pointer, action);
    action.start(e.localPosition, _pressure(e));
  }

  /// Makes the chosen shape (or line, or arrow) from corner [a] to corner [b].
  static BoardItem Function(Offset a, Offset b) _shapeMaker(
    ToolController tools,
  ) {
    final shape = tools.shape, colour = tools.shapeColor;
    final width = tools.shapeWidth;
    final kind = shape.kind;
    if (kind == null) {
      return (a, b) => LineItem(
        a: a,
        b: b,
        color: colour,
        width: width,
        end: shape.end,
        curve: shape.curve,
        elbow: shape.elbow,
        line: tools.shapeLine,
      );
    }
    final fill = shape.solid
        ? colour
        : (kind.fillable ? tools.shapeFill : null);
    return (a, b) => ShapeItem(
      kind: kind,
      a: a,
      b: b,
      color: colour,
      width: width,
      fill: fill,
      line: shape.lineStyle ?? tools.shapeLine,
    );
  }

  /// The selection's frame on screen, if something is selected.
  Rect? get _selectionBox {
    final b = _selection.bounds;
    if (b == null) return null;
    return Rect.fromPoints(
      _view.toScreen(b.topLeft),
      _view.toScreen(b.bottomRight),
    ).inflate(6);
  }

  /// The part of the selection's frame under [screen], if any.
  _SelectionPart? _onSelection(Offset screen) {
    final box = _selectionBox;
    if (box == null) return null;
    if ((screen - box.bottomRight).distance <= 22) return _SelectionPart.resize;
    return box.contains(screen) ? _SelectionPart.frame : null;
  }

  _Action _selectAction(Offset screen) {
    if (_styleOpen) setState(() => _styleOpen = false);
    final page = _view.toPage(screen);
    switch (_onSelection(screen)) {
      case _SelectionPart.resize:
        return _TransformAction(this, page, resize: true);
      case _SelectionPart.frame:
        return _TransformAction(this, page);
      case null:
    }
    // Not a change to the current selection: an unused lasso cut goes back first.
    _selection.settleCut();
    if (widget.tools.selectMode == SelectMode.lasso) {
      return _SelectAreaAction(this, lasso: true);
    }
    // Part select: the top-most item under the finger, ready to be dragged.
    final items = widget.content.items;
    for (var i = items.length - 1; i >= 0; i--) {
      if (items[i].hitBy(page, 10 / _view.scale)) {
        _selection.set({items[i]});
        return _TransformAction(this, page);
      }
    }
    return _SelectAreaAction(this, lasso: false);
  }

  void _begin(int pointer, _Action action) {
    _action = action;
    _actionPointer = pointer;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _tapPointer &&
        (e.localPosition - _tapStart).distance >
            (_isTouch(e.kind) ? kTouchSlop : kTouchSlop / 2)) {
      _tapPointer = null; // it moved: a line, not a tap
    }
    final hold = _hold;
    if (hold != null && hold.has(e.pointer)) {
      hold.move(e.pointer, e.localPosition);
      return;
    }
    if (_touches.containsKey(e.pointer)) _touches[e.pointer] = e.localPosition;
    final pinch = _pinch;
    if (pinch != null && pinch.ids.contains(e.pointer)) {
      pinch.update(_touches, _view);
      return;
    }
    if (e.pointer == _actionPointer) {
      _action!.move(e.localPosition, _pressure(e));
    }
  }

  void _up(PointerEvent e, {required bool cancelled}) {
    if (e.pointer == _stylusDown) _stylusDown = null;
    if (e.pointer == _tapPointer) {
      _tapPointer = null;
      if (!cancelled &&
          e.timeStamp - _tapStamp <= DrawingSurface.tapTime &&
          widget.onTap!(e.localPosition)) {
        // The page used the tap: what the tool began goes.
        _touches.remove(e.pointer);
        if (e.pointer == _actionPointer) _cancelAction();
        if (_touches.isEmpty) _waitForAllUp = false;
        return;
      }
    }
    final hold = _hold;
    if (hold != null && hold.has(e.pointer)) {
      if (hold.removePointer(e.pointer)) {
        cancelled ? hold.cancel() : hold.finish();
        _hold = null;
      }
      return;
    }
    final wasTouch = _touches.remove(e.pointer) != null;
    if (_pinch != null && wasTouch) {
      _endPinch();
    } else if (e.pointer == _actionPointer) {
      cancelled ? _action!.cancel() : _action!.end();
      _action = null;
      _actionPointer = null;
    }
    if (_touches.isEmpty) _waitForAllUp = false;
  }

  void _endPinch() {
    if (_pinch == null) return;
    _pinch = null;
    _waitForAllUp = _touches.isNotEmpty; // the finger still down does nothing
  }

  void _cancelAction() {
    _action?.cancel();
    _action = null;
    _actionPointer = null;
  }

  void _signal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      final keys = HardwareKeyboard.instance;
      if (keys.isControlPressed || keys.isMetaPressed) {
        _view.zoomAt(e.localPosition, math.exp(-e.scrollDelta.dy / 300));
      } else {
        _view.panBy(-e.scrollDelta);
      }
    } else if (e is PointerScaleEvent) {
      _view.zoomAt(e.localPosition, e.scale);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _surface(),
      _selectionOverlay(),
      if (_editing != null) _textEditor(),
    ],
  );

  /// The text box while typing, placed where the text will be, at the board's zoom.
  Widget _textEditor() => ListenableBuilder(
    listenable: _view,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final session = _editing!;
        final note = session.original is NoteItem
            ? session.original as NoteItem
            : null;
        final direction = textDirectionOf(_text.text);
        final at = _view.toScreen(session.anchor);
        final TextStyle style;
        final double width;
        if (note != null) {
          final pad = note.rect.width * 0.07;
          style = TextStyle(
            fontFamily: TextItemStyle.inter,
            fontFamilyFallback: TextItemStyle.fallback,
            fontSize: note.rect.width / 11 * _view.scale,
            height: 1.25,
            color: const Color(0xFF2F2A1F),
          );
          width = (note.rect.width - 2 * pad) * _view.scale;
        } else {
          style = session.style.toTextStyle(scale: _view.scale);
          width = 0;
        }
        final rtl = direction == TextDirection.rtl && note == null;
        final notePad = note == null
            ? 0.0
            : note.rect.width * 0.07 * _view.scale;
        final field = TextField(
          key: const ValueKey('text-editor'),
          controller: _text,
          focusNode: _textFocus,
          maxLines: null,
          style: style,
          cursorColor: BoardedColors.accent,
          textDirection: direction,
          textAlign: direction == TextDirection.rtl
              ? TextAlign.right
              : TextAlign.left,
          onChanged: (_) =>
              setState(() {}), // writing direction follows the first letter
          decoration: InputDecoration.collapsed(
            hintText: note == null ? 'Type here' : 'Note',
            hintStyle: style.copyWith(
              color: style.color?.withValues(alpha: 0.35),
            ),
          ),
        );
        if (note != null) {
          // The note itself stays in view while typing, with its colours above.
          final rect = Rect.fromPoints(
            _view.toScreen(note.rect.topLeft),
            _view.toScreen(note.rect.bottomRight),
          );
          return Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: session.noteColor,
                    borderRadius: BorderRadius.circular(
                      rect.shortestSide * 0.04,
                    ),
                    border: Border.all(
                      color: BoardedColors.accent.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(notePad),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(width: width, child: field),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: rect.left,
                top: math.max(4, rect.top - 50),
                child: Pill(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < NoteItem.colours.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Swatch(
                            key: ValueKey('note-colour-$i'),
                            colour: NoteItem.colours[i],
                            chosen:
                                session.noteColor?.withValues(alpha: 1) ==
                                NoteItem.colours[i],
                            onTap: () {
                              final colour = NoteItem.colours[i].withValues(
                                alpha: session.noteColor?.a ?? 1,
                              );
                              setState(() => session.noteColor = colour);
                              widget.tools.noteColor = colour;
                              _textFocus.requestFocus();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        final editor = DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: BoardedColors.accent.withValues(alpha: 0.6),
            ),
            borderRadius: BorderRadius.circular(4),
          ),
          child: note != null
              ? SizedBox(width: width, child: field)
              : ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: 80,
                    maxWidth: math.max(
                      120,
                      rtl ? at.dx - 8 : box.maxWidth - at.dx - 8,
                    ),
                  ),
                  child: IntrinsicWidth(child: field),
                ),
        );
        return Stack(
          children: [
            Positioned(
              left: rtl ? null : at.dx + notePad,
              right: rtl ? box.maxWidth - at.dx : null,
              top: at.dy + notePad,
              child: editor,
            ),
          ],
        );
      },
    ),
  );

  /// The selection's frame, its resize handle and its bar (Duplicate, Delete).
  /// Frame and handle let touches through to the surface below; the bar does not.
  Widget _selectionOverlay() => ListenableBuilder(
    listenable: Listenable.merge([_selection, _view, widget.tools]),
    builder: (context, _) {
      final box = _selectionBox;
      if (box == null || widget.tools.tool != Tool.select) {
        return const SizedBox.shrink();
      }
      return Stack(
        children: [
          // A light edge outside the frame, so it shows on dark pages too.
          Positioned.fromRect(
            rect: box.inflate(1.5),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: _halo, width: 1.5),
                  borderRadius: BorderRadius.circular(5.5),
                ),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: box,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: BoardedColors.accent, width: 1.5),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          Positioned(
            left: box.right - 9,
            top: box.bottom - 9,
            child: IgnorePointer(
              child: Container(
                key: const ValueKey('select-resize'),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: BoardedColors.accent, width: 2.5),
                ),
              ),
            ),
          ),
          Positioned(
            left: box.left,
            top: box.top >= 56 ? box.top - 52 : box.bottom + 12,
            child: Pill(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PillButton(
                    key: const ValueKey('select-duplicate'),
                    icon: 'duplicate',
                    tooltip: 'Duplicate',
                    onPressed: () => _selection.duplicateIn(
                      widget.content,
                      const Offset(24, 24) / _view.scale,
                    ),
                  ),
                  if (_selection.items.length == 1 &&
                      (_selection.items.single is TextItem ||
                          _selection.items.single is NoteItem))
                    PillButton(
                      key: const ValueKey('select-edit'),
                      icon: 'edit',
                      tooltip: 'Edit text',
                      onPressed: () =>
                          _startEditing(item: _selection.items.single),
                    ),
                  if (_selection.items.any((i) => i is! ImageItem))
                    PillButton(
                      key: const ValueKey('select-style'),
                      icon: 'palette',
                      tooltip: 'Color and style',
                      onPressed: () => setState(() => _styleOpen = !_styleOpen),
                    ),
                  PillButton(
                    key: const ValueKey('select-delete'),
                    icon: 'delete',
                    tooltip: 'Delete',
                    onPressed: () => _selection.deleteFrom(widget.content),
                  ),
                ],
              ),
            ),
          ),
          if (_styleOpen) _stylePopup(box),
        ],
      );
    },
  );

  /// The Style popup, beside the selection (right if there is room, else left).
  Widget _stylePopup(Rect box) => LayoutBuilder(
    builder: (context, space) {
      const width = 296.0;
      final right = box.right + 14 + width <= space.maxWidth;
      return Stack(
        children: [
          Positioned(
            left: right ? box.right + 14 : null,
            right: right ? null : space.maxWidth - box.left + 14,
            top: box.top.clamp(8.0, math.max(8.0, space.maxHeight - 200)),
            child: KeyedSubtree(
              key: const ValueKey('select-style-panel'),
              child: ItemStylePanel(
                items: _selection.items,
                onChange: _restyle,
                onEyedropper: (apply) {
                  setState(() => _styleOpen = false);
                  widget.tools.startEyedropper(apply);
                },
              ),
            ),
          ),
        ],
      );
    },
  );

  /// The view learns the pane's size as it is laid out: what was in the middle
  /// stays there when the pane changes size (split screen, a turned tablet),
  /// and a PDF stays centred. Listeners hear of it once the frame is done.
  Widget _surface() => LayoutBuilder(
    builder: (context, box) {
      final view = _view;
      if (view.resize(box.biggest)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(view, _view)) view.announce();
        });
      }
      return _pointerArea();
    },
  );

  Widget _pointerArea() => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: (e) => _up(e, cancelled: false),
    onPointerCancel: (e) => _up(e, cancelled: true),
    onPointerSignal: _signal,
    onPointerPanZoomStart: (_) => _panZoomScale = 1,
    onPointerPanZoomUpdate: (e) {
      _view.panBy(e.localPanDelta);
      _view.zoomAt(e.localPosition, e.scale / _panZoomScale);
      _panZoomScale = e.scale;
    },
    child: ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.background case final background?)
            RepaintBoundary(
              child: CustomPaint(
                painter: _BackgroundPainter(
                  background,
                  _view,
                  MediaQuery.devicePixelRatioOf(context),
                  _paper,
                ),
              ),
            ),
          RepaintBoundary(
            child: CustomPaint(
              painter: _InkPainter(
                widget.content,
                _view,
                _ink,
                _snapshot,
                widget.images,
                MediaQuery.devicePixelRatioOf(context),
              ),
            ),
          ),
          RepaintBoundary(
            child: CustomPaint(painter: _LivePainter(_live, _view)),
          ),
          if (widget.geometry case final geometry?) ...[
            RepaintBoundary(
              child: CustomPaint(painter: GeometryPainter(geometry, _view)),
            ),
            RepaintBoundary(
              child: CustomPaint(
                painter: GeometryFeedbackPainter(geometry, _view),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// What a pointer is doing.

/// The selection frame's parts a pointer can take hold of.
enum _SelectionPart { frame, resize }

abstract class _Action {
  void start(Offset screen, double pressure) {}
  void move(Offset screen, double pressure);
  void end();
  void cancel();
}

/// Drawing along a geometry tool's edge (see [GeometryGesture]).
class _GeometryAction extends _Action {
  _GeometryAction(this.s, this.gesture, this.pointer);

  final _DrawingSurfaceState s;
  final GeometryGesture gesture;
  final int pointer;

  @override
  void move(Offset screen, double pressure) => gesture.move(pointer, screen);

  @override
  void end() {
    final stroke = gesture.finish();
    if (stroke != null) s.widget.content.add(stroke);
  }

  @override
  void cancel() => gesture.cancel();
}

class _StrokeAction extends _Action {
  _StrokeAction(
    this.s,
    StrokeKind kind,
    Color color,
    double width,
    bool withPressure,
  ) : live = LiveStroke(
        kind: kind,
        color: color,
        width: width,
        withPressure: withPressure,
      );

  final _DrawingSurfaceState s;

  /// The line so far; it grows in place (only its newest part is rebuilt).
  final LiveStroke live;

  @override
  void start(Offset screen, double pressure) {
    live.add(s._view.toPage(screen), pressure);
    s._live.show(stroke: live);
  }

  @override
  void move(Offset screen, double pressure) {
    final p = s._view.toPage(screen);
    if ((p - live.points.last).distance * s._view.scale < 0.75) {
      return; // under a pixel
    }
    live.add(p, pressure);
    s._live.changed();
  }

  @override
  void end() {
    // Drop points that do not change the line by a third of a screen pixel.
    final points = live.points, pressures = live.pressures;
    final keep = simplifyForCurve(points, 0.3 / s._view.scale);
    s.widget.content.add(
      Stroke(
        kind: live.kind,
        color: live.color,
        width: live.width,
        points: [for (final i in keep) points[i]],
        pressures: live.withPressure
            ? [for (final i in keep) pressures[i]]
            : null,
      ),
    );
    s._live.clear();
  }

  @override
  void cancel() => s._live.clear();
}

class _EraseAction extends _Action {
  _EraseAction(this.s, this.mode) : before = s.widget.content.items;

  final _DrawingSurfaceState s;
  final EraserMode mode;
  final List<BoardItem> before;
  Offset? _last;
  final List<Offset> _lasso = [];

  /// The eraser's size on screen, whatever the zoom (set in its panel).
  double get _screenRadius => (s.widget.tools.eraserSizeOf(mode) ?? 0) / 2;

  void _rub(Offset from, Offset to) {
    final content = s.widget.content, r = _screenRadius / s._view.scale;
    content.preview(
      mode == EraserMode.pixel
          ? eraseAlong(content.items, from, to, r)
          : eraseWhole(content.items, from, to, r),
    );
  }

  @override
  void start(Offset screen, double pressure) => move(screen, pressure);

  @override
  void move(Offset screen, double pressure) {
    final p = s._view.toPage(screen);
    if (mode == EraserMode.lasso) {
      if (_lasso.isEmpty || (p - _lasso.last).distance * s._view.scale >= 2) {
        _lasso.add(p);
      }
      s._live.show(lasso: [for (final q in _lasso) s._view.toScreen(q)]);
      return;
    }
    _rub(_last ?? p, p);
    _last = p;
    s._live.show(eraserAt: screen, eraserRadius: _screenRadius);
  }

  @override
  void end() {
    final content = s.widget.content;
    if (mode == EraserMode.lasso) {
      content.preview(eraseInside(content.items, _lasso));
    }
    content.commit(before);
    s._live.clear();
  }

  @override
  void cancel() {
    s.widget.content.preview(before);
    s._live.clear();
  }
}

/// Shapes and arrows: drag from one corner to the other. A tap places a shape of
/// [tapSize] screen pixels (when given); arrows need a drag.
class _ShapeAction extends _Action {
  _ShapeAction(this.s, this.make, {this.tapSize});

  final _DrawingSurfaceState s;
  final BoardItem Function(Offset a, Offset b) make;
  final double? tapSize;
  Offset? _a, _b;

  @override
  void start(Offset screen, double pressure) =>
      _a = _b = s._view.toPage(screen);

  @override
  void move(Offset screen, double pressure) {
    _b = s._view.toPage(screen);
    s._live.show(item: make(_a!, _b!));
  }

  @override
  void end() {
    final a = _a!, b = _b!;
    final dragged = (b - a).distance * s._view.scale >= 6;
    if (dragged) {
      s.widget.content.add(make(a, b));
    } else if (tapSize != null) {
      final half = Offset(tapSize!, tapSize!) / (2 * s._view.scale);
      s.widget.content.add(make(a - half, a + half));
    }
    s._live.clear();
  }

  @override
  void cancel() => s._live.clear();
}

/// Moves the selection, or (with [resize]) scales it from its top-left corner.
class _TransformAction extends _Action {
  _TransformAction(this.s, this.from, {this.resize = false})
    : before = s.widget.content.items,
      cutBefore = s._selection.cutBefore(s.widget.content),
      chosen = s._selection.items,
      origin = s._selection.bounds?.topLeft ?? Offset.zero;

  final _DrawingSurfaceState s;
  final Offset from;
  final bool resize;
  final List<BoardItem> before;

  /// The page before a lasso cut that this move is the first change to.
  final List<BoardItem>? cutBefore;
  final Set<BoardItem> chosen;
  final Offset origin;

  @override
  void move(Offset screen, double pressure) {
    final p = s._view.toPage(screen);
    BoardItem change(BoardItem item) {
      if (!resize) return item.transformed(delta: p - from);
      final d0 = (from - origin).distance;
      final scale = d0 == 0
          ? 1.0
          : ((p - origin).distance / d0).clamp(0.1, 20.0);
      return item.transformed(scale: scale, origin: origin);
    }

    final moved = <BoardItem>[];
    final next = [
      for (final item in before)
        if (chosen.contains(item)) (moved..add(change(item))).last else item,
    ];
    s.widget.content.preview(next);
    s._selection.set(moved);
  }

  @override
  void end() {
    final content = s.widget.content;
    if (identical(content.items, before)) return; // a tap: nothing moved
    s._selection.keepCut();
    content.commit(cutBefore ?? before);
  }

  @override
  void cancel() {
    s.widget.content.preview(before);
    s._selection.set(chosen);
  }
}

/// Selects what a box (part select, dragging on empty space) or a loop (lasso) covers.
class _SelectAreaAction extends _Action {
  _SelectAreaAction(this.s, {required this.lasso});

  final _DrawingSurfaceState s;
  final bool lasso;
  final List<Offset> _points = [];

  @override
  void start(Offset screen, double pressure) {
    s._selection.clear();
    _points.add(s._view.toPage(screen));
  }

  @override
  void move(Offset screen, double pressure) {
    final p = s._view.toPage(screen);
    if (lasso) {
      if ((p - _points.last).distance * s._view.scale >= 2) _points.add(p);
      s._live.show(lasso: [for (final q in _points) s._view.toScreen(q)]);
    } else {
      _points
        ..length = 1
        ..add(p);
      s._live.show(
        box: Rect.fromPoints(s._view.toScreen(_points.first), screen),
      );
    }
  }

  @override
  void end() {
    s._live.clear();
    final List<Offset> area;
    if (lasso) {
      area = _points;
    } else if (_points.length < 2) {
      area = const [];
    } else {
      final r = Rect.fromPoints(_points.first, _points.last);
      area = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
    }
    if (area.length < 3) return; // a tap on empty space: nothing selected
    final content = s.widget.content;
    if (lasso) {
      // The lasso cuts lines and shapes at the loop (a preview until it is used).
      final before = content.items;
      final cut = cutWithLoop(before, area);
      if (identical(cut.items, before)) {
        s._selection.set(cut.chosen);
      } else {
        content.preview(cut.items);
        s._selection.setAfterCut(cut.chosen, page: content, before: before);
      }
      return;
    }
    // The box picks whole things.
    s._selection.set([
      for (final item in content.items)
        if (item.shareInside(area) >= 0.6) item,
    ]);
  }

  @override
  void cancel() => s._live.clear();
}

/// Text tool: a tap types (new text, or edits the text or note under the finger);
/// a drag moves the board instead.
class _TextTapAction extends _Action {
  _TextTapAction(this.s, this._first) : _last = _first;

  final _DrawingSurfaceState s;
  final Offset _first;
  Offset _last;
  bool _panning = false;

  @override
  void move(Offset screen, double pressure) {
    if (!_panning && (screen - _first).distance < 8) return;
    _panning = true;
    s._view.panBy(screen - _last);
    _last = screen;
  }

  @override
  void end() {
    if (_panning) return;
    final page = s._view.toPage(_first);
    final existing = s._textAt(page);
    s._startEditing(page: existing == null ? page : null, item: existing);
  }

  @override
  void cancel() {}
}

class _TextSession {
  _TextSession({
    required this.before,
    required this.original,
    required this.anchor,
    required this.style,
  }) : noteColor = original is NoteItem ? original.color : null;

  final List<BoardItem> before;
  final BoardItem? original;
  final Offset anchor;
  TextItemStyle style;

  /// A sticky note's colour, which can be changed while typing in it.
  Color? noteColor;
}

class _PanAction extends _Action {
  _PanAction(this.s, this._last);

  final _DrawingSurfaceState s;
  Offset _last;

  @override
  void move(Offset screen, double pressure) {
    s._view.panBy(screen - _last);
    _last = screen;
  }

  @override
  void end() {}

  @override
  void cancel() {}
}

class _Pinch {
  _Pinch(this.ids, Map<int, Offset> touches) {
    _remember(touches);
  }

  final List<int> ids;
  late Offset _centre;
  late double _distance;

  void _remember(Map<int, Offset> t) {
    final a = t[ids[0]]!, b = t[ids[1]]!;
    _centre = Offset.lerp(a, b, 0.5)!;
    _distance = (a - b).distance;
  }

  void update(Map<int, Offset> t, ZoomPan view) {
    final oldCentre = _centre, oldDistance = _distance;
    _remember(t);
    view.panBy(_centre - oldCentre);
    if (oldDistance > 0) view.zoomAt(_centre, _distance / oldDistance);
  }
}

// ---------------------------------------------------------------------------
// Painting.

/// What is being drawn right now (not yet on the page).
class _Live extends ChangeNotifier {
  BoardItem? item;

  /// A line being drawn (it changes in place: see [changed]).
  LiveStroke? stroke;
  Offset? eraserAt;
  double eraserRadius = 0;
  List<Offset> lasso = const [];
  Rect? box;

  void show({
    BoardItem? item,
    LiveStroke? stroke,
    Offset? eraserAt,
    double eraserRadius = 0,
    List<Offset> lasso = const [],
    Rect? box,
  }) {
    this.item = item;
    this.stroke = stroke;
    this.eraserAt = eraserAt;
    this.eraserRadius = eraserRadius;
    this.lasso = lasso;
    this.box = box;
    notifyListeners();
  }

  void clear() => show();

  /// [stroke] grew.
  void changed() => notifyListeners();
}

/// Something drawn under a surface's ink, in page coordinates (a PDF's pages,
/// a board page's paper).
abstract class SurfaceBackground implements Listenable {
  /// The colour of an empty spot: what the eyedropper finds there.
  Color get paper;

  /// Whether it may be shown as one picture while the page moves and zooms
  /// (drawn sharp again once it stops), because drawing it on every frame
  /// would cost too much: dense paper, yes; a PDF, no (its pages arrive and
  /// sharpen while it moves).
  bool get pictureWhileMoving;

  /// Paints what lies in [visible] (page coordinates); [pixelsPerUnit] (device
  /// pixels) says how sharp it must be, [devicePixelRatio] how many device
  /// pixels make one screen pixel.
  void paint(
    Canvas canvas,
    Rect visible,
    double pixelsPerUnit,
    double devicePixelRatio,
  );
}

/// The light edge under outlines and frames (dark pages).
const Color _halo = Color(0xCCFFFFFF);

/// A background shown as one picture while the page moves (see
/// [SurfaceBackground.pictureWhileMoving]); [version] counts its changes, so a
/// changed background gets a new picture at once.
class _PaperPicture {
  final InkSnapshot snapshot = InkSnapshot();
  int version = 0;

  void changed() => version++;
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter(this.background, this.view, this.dpr, this.picture)
    : super(repaint: Listenable.merge([background, view, picture.snapshot]));

  final SurfaceBackground background;
  final ZoomPan view;
  final double dpr;
  final _PaperPicture picture;

  @override
  void paint(Canvas canvas, Size size) {
    void draw(Canvas canvas, Rect visible) =>
        background.paint(canvas, visible, view.scale * dpr, dpr);
    if (background.pictureWhileMoving) {
      picture.snapshot.paint(
        canvas,
        size,
        view: view,
        dpr: dpr,
        items: const [],
        imagesVersion: picture.version,
        drawInk: draw,
        drawItem: (_, _) {},
      );
      return;
    }
    picture.snapshot.clear();
    final visible = Rect.fromPoints(
      view.toPage(Offset.zero),
      view.toPage(Offset(size.width, size.height)),
    );
    canvas
      ..save()
      ..translate(view.offset.dx, view.offset.dy)
      ..scale(view.scale);
    draw(canvas, visible);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) =>
      old.background != background ||
      old.view != view ||
      old.dpr != dpr ||
      old.picture != picture;
}

class _InkPainter extends CustomPainter {
  _InkPainter(
    this.content,
    this.view,
    this.cache,
    this.snapshot,
    this.images,
    this.dpr,
  ) : super(repaint: Listenable.merge([content, view, snapshot, ?images]));

  final PageContent content;
  final ZoomPan view;
  final InkChunks cache;
  final InkSnapshot snapshot;
  final ImageLibrary? images;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    cache.update(content.items, images: images);
    snapshot.paint(
      canvas,
      size,
      view: view,
      dpr: dpr,
      items: content.items,
      imagesVersion: images?.version ?? 0,
      drawInk: cache.paint,
      drawItem: (canvas, item) => paintItem(canvas, item, images: images),
    );
  }

  @override
  bool shouldRepaint(_InkPainter old) =>
      !identical(old.content, content) ||
      !identical(old.view, view) ||
      old.dpr != dpr;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.live, this.view)
    : super(repaint: Listenable.merge([live, view]));

  final _Live live;
  final ZoomPan view;

  @override
  void paint(Canvas canvas, Size size) {
    final item = live.item;
    if (item != null) {
      canvas
        ..save()
        ..translate(view.offset.dx, view.offset.dy)
        ..scale(view.scale);
      paintItem(canvas, item);
      canvas.restore();
    }
    final stroke = live.stroke;
    if (stroke != null) {
      canvas
        ..save()
        ..translate(view.offset.dx, view.offset.dy)
        ..scale(view.scale);
      stroke.paint(canvas);
      canvas.restore();
    }
    // Each outline has a light edge under it, so it shows on dark pages too
    // (on white pages the edge cannot be seen).
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = _halo;
    final at = live.eraserAt;
    if (at != null) {
      canvas
        ..drawCircle(
          at,
          live.eraserRadius,
          Paint()..color = const Color(0x22000000),
        )
        ..drawCircle(at, live.eraserRadius, halo)
        ..drawCircle(
          at,
          live.eraserRadius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0x99000000),
        );
    }
    final box = live.box;
    if (box != null) {
      canvas
        ..drawRect(box, Paint()..color = const Color(0x144C8DFF))
        ..drawRect(box, halo)
        ..drawRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF4C8DFF),
        );
    }
    if (live.lasso.length > 1) {
      final path = Path()..addPolygon(live.lasso, true);
      canvas
        ..drawPath(path, Paint()..color = const Color(0x144C8DFF))
        ..drawPath(path, halo)
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF4C8DFF),
        );
    }
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      !identical(old.live, live) || !identical(old.view, view);
}
