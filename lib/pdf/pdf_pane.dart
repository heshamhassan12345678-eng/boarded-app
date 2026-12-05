import 'package:material_ui/material_ui.dart';

import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/selection.dart';
import '../tools/tool.dart';
import 'pdf_background.dart';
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
  });

  final PdfSession session;
  final ToolController tools;
  final Selection selection;
  final EditRequests edits;
  final ImageLibrary? images;
  final VoidCallback? onTouched;

  /// Fits the page width into [width] with a margin, at the top (done when a PDF
  /// opens, before it is shown).
  static void fitWidth(PdfSession session, double width) {
    final margin = width < 600 ? 12.0 : 32.0;
    final scale = ((width - 2 * margin) / session.layout.pageWidth).clamp(
      0.25,
      4.0,
    );
    session.viewport.setView(scale, Offset(margin, margin));
  }

  @override
  State<PdfPane> createState() => _PdfPaneState();
}

class _PdfPaneState extends State<PdfPane> {
  late PdfBackground _background = PdfBackground(widget.session);

  @override
  void didUpdateWidget(PdfPane old) {
    super.didUpdateWidget(old);
    if (old.session != widget.session) {
      _background.dispose();
      _background = PdfBackground(widget.session);
    }
  }

  @override
  void dispose() {
    _background.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      return ColoredBox(
        key: const ValueKey('pdf-pane'),
        color: const Color(0xFFE8EAED),
        child: DrawingSurface(
          key: ObjectKey(widget.session),
          content: widget.session.content,
          viewport: widget.session.viewport,
          tools: widget.tools,
          images: widget.images,
          onTouched: widget.onTouched,
          selection: widget.selection,
          edits: widget.edits,
          background: _background,
        ),
      );
    },
  );
}
