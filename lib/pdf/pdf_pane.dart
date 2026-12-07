import 'package:material_ui/material_ui.dart';

import '../geometry/geometry_tools.dart';
import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/selection.dart';
import '../tools/tool.dart';
import 'page_button.dart';
import 'pdf_background.dart';
import 'pdf_scroll_bar.dart';
import 'pdf_session.dart';

/// A PDF with notes on it: the same drawing surface and tools as the board, with
/// the pages underneath. Two fingers (or the mouse wheel) scroll the pages.
class PdfPane extends StatefulWidget {
  const PdfPane({
    super.key,
    required this.session,
    required this.tools,
    required this.selection,
    required this.edits,
    this.images,
    this.onTouched,
    this.besidePills = false,
    this.besideHandle = false,
    this.geometry,
  });

  final PdfSession session;
  final ToolController tools;
  final Selection selection;
  final EditRequests edits;
  final ImageLibrary? images;
  final VoidCallback? onTouched;

  /// The geometry tools lying on this PDF.
  final GeometryTools? geometry;

  /// The pane starts at the screen's left edge and is narrow: the page button
  /// goes above the zoom and undo buttons.
  final bool besidePills;

  /// The pane reaches the screen's right edge, where the 3-dot menu's handle
  /// is: the scroll bar stays left of it.
  final bool besideHandle;

  /// The space left above a page shown at the top (as when the PDF opens).
  static double marginFor(double width) => width < 600 ? 12.0 : 32.0;

  /// Fits the page width into [width] with a margin, at the top (done when a PDF
  /// opens, before it is shown).
  static void fitWidth(PdfSession session, double width) {
    final margin = marginFor(width);
    final scale = ((width - 2 * margin) / session.layout.pageWidth).clamp(
      0.25,
      4.0,
    );
    session.viewport.setView(scale, Offset(margin, margin));
  }

  @override
  State<PdfPane> createState() => PdfPaneState();
}

class PdfPaneState extends State<PdfPane> with SingleTickerProviderStateMixin {
  late PdfBackground _background = PdfBackground(widget.session);

  @override
  void didUpdateWidget(PdfPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _background.dispose();
      _background = PdfBackground(widget.session);
    }
  }

  @override
  void dispose() {
    _background.dispose();
    _move.dispose();
    super.dispose();
  }

  Size _size = Size.zero;
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  /// The page in the middle of the pane, from 0.
  int get currentPage {
    final session = widget.session;
    final middle = session.viewport.toPage(_size.center(Offset.zero));
    return session.layout.pageAt(middle.dy);
  }

  /// Moves (smoothly) to the top of page [index], from 0, keeping the zoom.
  void showPage(int index) {
    final session = widget.session;
    final pages = session.layout.pages;
    if (pages.isEmpty) return;
    final view = session.viewport;
    final top = pages[index.clamp(0, pages.length - 1)].top;
    final from = view.offset;
    final to = Offset(
      from.dx,
      PdfPane.marginFor(_size.width) - top * view.scale,
    );
    void step() {
      final t = Curves.easeOutCubic.transform(_move.value);
      view.setView(view.scale, Offset.lerp(from, to, t)!);
    }

    _move
      ..stop()
      ..reset();
    _move.addListener(step);
    _move.forward().whenCompleteOrCancel(() => _move.removeListener(step));
  }

  /// The page [by] pages on (back when negative).
  void turnPage(int by) => showPage(currentPage + by);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = box.biggest;
      final session = widget.session;
      return Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              key: const ValueKey('pdf-pane'),
              color: const Color(0xFFE8EAED),
              child: DrawingSurface(
                key: ObjectKey(session),
                content: session.content,
                viewport: session.viewport,
                tools: widget.tools,
                images: widget.images,
                onTouched: widget.onTouched,
                selection: widget.selection,
                edits: widget.edits,
                background: _background,
                geometry: widget.geometry,
              ),
            ),
          ),
          Positioned(
            top: 8,
            // Above the page button.
            bottom: (widget.besidePills ? 76 : 12) + 56,
            right: widget.besideHandle ? 30 : 0,
            width: PdfScrollBar.width,
            child: PdfScrollBar(
              session: session,
              paneHeight: _size.height,
              margin: PdfPane.marginFor(_size.width),
              onTouched: widget.onTouched,
            ),
          ),
          Positioned(
            right: 12,
            bottom: widget.besidePills ? 76 : 12,
            child: ListenableBuilder(
              listenable: session.viewport,
              builder: (context, _) => PdfPageButton(
                page: currentPage + 1,
                count: session.layout.pages.length,
                onGoTo: (page) => showPage(page - 1),
              ),
            ),
          ),
        ],
      );
    },
  );
}
