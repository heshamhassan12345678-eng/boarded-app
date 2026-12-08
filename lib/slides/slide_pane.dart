import 'package:material_ui/material_ui.dart';

import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/selection.dart';
import '../geometry/geometry_tools.dart';
import '../pdf/page_button.dart';
import '../pdf/pdf_background.dart';
import '../tools/tool.dart';
import 'slide_session.dart';

/// A PowerPoint, one slide at a time, fitted on grey, with notes on it: the
/// same drawing surface and tools as the board and PDFs. `‹ Slide 3 / 20 ›`
/// turns the slides.
class SlidePane extends StatefulWidget {
  const SlidePane({
    super.key,
    required this.session,
    required this.tools,
    required this.selection,
    required this.edits,
    this.images,
    this.onTouched,
    this.besidePills = false,
    this.geometry,
  });

  final SlideSession session;
  final ToolController tools;
  final Selection selection;
  final EditRequests edits;
  final ImageLibrary? images;
  final VoidCallback? onTouched;

  /// The geometry tools lying on this presentation.
  final GeometryTools? geometry;

  /// The pane starts at the screen's left edge and is narrow: the slide
  /// button goes above the zoom and undo buttons.
  final bool besidePills;

  @override
  State<SlidePane> createState() => SlidePaneState();
}

class SlidePaneState extends State<SlidePane> {
  late DocumentPagesBackground _background = _backgroundOf(widget.session);

  static DocumentPagesBackground _backgroundOf(SlideSession s) =>
      DocumentPagesBackground(s.pages, (_) => [(s.current, s.slideRect)]);

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_slideChanged);
    _fitSoon();
  }

  @override
  void didUpdateWidget(SlidePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_slideChanged);
      widget.session.addListener(_slideChanged);
      _background.dispose();
      _background = _backgroundOf(widget.session);
      _fitSoon();
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_slideChanged);
    _background.dispose();
    super.dispose();
  }

  /// Fits the slide once the pane has its size.
  void _fitSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) widget.session.fit();
  });

  void _slideChanged() {
    // What was chosen lies on the slide just left.
    widget.selection.clear();
    setState(() {});
  }

  /// The slide [by] slides on (back when negative).
  void turnSlide(int by) => widget.session.goTo(widget.session.current + by);

  /// The slide fitted to the pane again.
  void fit() => widget.session.fit();

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            key: const ValueKey('slide-pane'),
            color: const Color(0xFFE8EAED),
            child: DrawingSurface(
              key: ObjectKey(session.content),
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
          right: 12,
          bottom: widget.besidePills ? 76 : 12,
          child: PdfPageButton(
            noun: 'Slide',
            page: session.current + 1,
            count: session.count,
            onGoTo: (slide) => session.goTo(slide - 1),
          ),
        ),
      ],
    );
  }
}
