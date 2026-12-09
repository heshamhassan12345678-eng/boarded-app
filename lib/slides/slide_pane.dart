import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../drawing/drawing_surface.dart';
import '../drawing/edit_requests.dart';
import '../drawing/image_library.dart';
import '../drawing/selection.dart';
import '../geometry/geometry_tools.dart';
import '../pdf/pdf_background.dart';
import '../theme.dart';
import '../tools/tool.dart';
import '../widgets/controls.dart';
import 'slide_deck.dart';
import 'slide_links.dart';
import 'slide_model.dart';
import 'slide_session.dart';

/// A PowerPoint, one slide at a time, fitted on grey, with notes on it: the
/// same drawing surface and tools as the board and PDFs. `← →` turn the
/// slides; beside them a button hides every button (the "clean" slide show:
/// a tap goes to the next slide, the pen writes).
///
/// The slide's own buttons and links (PowerPoint's action settings) work
/// with a tap: always in the clean show, with the hand tool, and with the
/// select tool where no writing is under the finger.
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
    this.clean = false,
    this.onToggleClean,
    this.onEndShow,
    this.openUrl,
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

  /// Every button hidden: a tap goes to the next slide.
  final bool clean;

  /// Hides or shows every button; null where that is not offered (split
  /// screen).
  final VoidCallback? onToggleClean;

  /// A slide's "End show" button was tapped.
  final VoidCallback? onEndShow;

  /// Opens a web link from a slide; the browser by default.
  final Future<void> Function(String url)? openUrl;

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

  /// A quick tap on the slide: a link of the slide's, or (clean show) the
  /// next slide. True when it was used.
  bool _tapped(Offset screen) {
    final tool = widget.tools.tool;
    final mayFollow =
        widget.clean ||
        tool == Tool.hand ||
        (tool == Tool.select && !_onWriting(screen));
    final link = mayFollow ? linkUnder(screen) : null;
    if (link != null) {
      follow(link);
      return true;
    }
    if (widget.clean) {
      turnSlide(1);
      return true;
    }
    return false;
  }

  bool _onWriting(Offset screen) {
    final view = widget.session.viewport;
    final page = view.toPage(screen);
    return widget.session.content.items.any(
      (i) => i.hitBy(page, 10 / view.scale),
    );
  }

  /// The slide's link under [screen] (a point in the pane), if any.
  SlideLink? linkUnder(Offset screen) {
    final session = widget.session;
    final source = session.source;
    if (source is! SlideDeck) return null;
    final deck = source.deck;
    if (session.current >= deck.slides.length) return null;
    final slide = deck.slides[session.current];
    if (!hasLinks(slide)) return null;
    final view = session.viewport;
    final rect = session.slideRect;
    final emuPerPage = deck.size.width / rect.width;
    return linkAt(
      slide,
      pageToEmu(view.toPage(screen), rect, deck.size),
      // About 8 screen pixels of room round each target, for fingers.
      slop: 8 / view.scale * emuPerPage,
      fonts: source.fonts,
    );
  }

  /// Does what a slide's [link] does.
  void follow(SlideLink link) {
    final s = widget.session;
    switch (link) {
      case JumpLink(:final jump):
        switch (jump) {
          case SlideJump.next:
            s.goTo(s.current + 1);
          case SlideJump.previous:
            s.goTo(s.current - 1);
          case SlideJump.first:
            s.goTo(0);
          case SlideJump.last:
            s.goTo(s.count - 1);
          case SlideJump.lastViewed:
            if (s.lastViewed case final last?) s.goTo(last);
          case SlideJump.end:
            widget.onEndShow?.call();
        }
      case SlideIndexLink(:final index):
        s.goTo(index);
      case WebLink(:final url):
        final open = widget.openUrl ?? _openInBrowser;
        open(url);
    }
  }

  static Future<void> _openInBrowser(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Boarded: could not open $url ($e).');
    }
  }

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
              onTap: _tapped,
            ),
          ),
        ),
        Positioned(
          right: 12,
          bottom: widget.besidePills && !widget.clean ? 76 : 12,
          child: widget.clean
              ? _ShowButtons(onPressed: widget.onToggleClean)
              : SlideButtons(
                  first: session.current == 0,
                  last: session.current >= session.count - 1,
                  onTurn: turnSlide,
                  onHide: widget.onToggleClean,
                ),
        ),
      ],
    );
  }
}

/// `← →` for the slides, and the button that hides every button.
class SlideButtons extends StatelessWidget {
  const SlideButtons({
    super.key,
    required this.first,
    required this.last,
    required this.onTurn,
    this.onHide,
  });

  final bool first, last;
  final ValueChanged<int> onTurn;
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) => Pill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PillButton(
          key: const ValueKey('pdf-page-prev'),
          icon: 'page_previous',
          tooltip: 'Previous slide',
          onPressed: first ? null : () => onTurn(-1),
        ),
        PillButton(
          key: const ValueKey('pdf-page-next'),
          icon: 'page_next',
          tooltip: 'Next slide',
          onPressed: last ? null : () => onTurn(1),
        ),
        if (onHide != null) ...[
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: BoardedColors.onPanelMuted,
          ),
          PillButton(
            key: const ValueKey('slides-hide-buttons'),
            icon: 'fullscreen',
            tooltip: 'Hide the buttons (a tap goes to the next slide)',
            onPressed: onHide,
          ),
        ],
      ],
    ),
  );
}

/// The one button left in the clean slide show: faint, until it is needed.
class _ShowButtons extends StatelessWidget {
  const _ShowButtons({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 0.4,
    child: Pill(
      child: PillButton(
        key: const ValueKey('slides-show-buttons'),
        icon: 'fullscreen_exit',
        tooltip: 'Show the buttons',
        onPressed: onPressed,
      ),
    ),
  );
}
