import 'package:material_ui/material_ui.dart';

import '../drawing/paper.dart';
import '../theme.dart';
import '../tools/panels/panel_parts.dart';
import '../tools/panels/style_controls.dart';
import '../tools/tool.dart';
import 'page_background.dart';

/// "Page background" from the 3-dot menu: the page colour, the paper, its
/// size and line colour, and "Use on every page". Changes show on the board at
/// once and are saved like zoom (they are not undo steps).
class BackgroundPanel extends StatelessWidget {
  const BackgroundPanel({
    super.key,
    required this.page,
    required this.tools,
    required this.onEveryPage,
  });

  /// The background of the page on the board.
  final PageBackgroundNotifier page;

  /// For the eyedropper and the custom colours.
  final ToolController tools;
  final VoidCallback onEveryPage;

  /// Line colours offered (any other with "+").
  static const List<Color> lineColours = [
    PageBackground.lightLines,
    Color(0xFF9E9E9E),
    Color(0xFFE53935),
    Color(0xFF1E88E5),
    Color(0xFF43A047),
    Color(0xFF000000),
    Color(0xFFFFFFFF),
    Color(0xFFFDD835),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: page,
    builder: (context, _) {
      final bg = page.value;
      void set(PageBackground next) => page.value = next;
      return ToolPanel(
        width: 262,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PanelLabel('Page color'),
                  ColourChoice(
                    keyPrefix: 'bg-colour',
                    colours: [for (final (_, c) in PageBackground.colours) c],
                    chosen: bg.colour,
                    onPick: (c) => set(bg.copyWith(colour: c)),
                    trailing: [
                      SquareIconButton(
                        key: const ValueKey('bg-colour-eyedropper'),
                        icon: 'eyedropper',
                        tooltip: 'Pick a color from the board',
                        onTap: () => tools.startEyedropper(
                          (c) => page.value = page.value.copyWith(colour: c),
                        ),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'The page color has no opacity: nothing lies behind '
                      'the page.',
                      style: TextStyle(
                        color: BoardedColors.onPanelMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  PanelLabel('Paper: ${bg.style.label}', top: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final style in PaperStyle.values)
                        _StyleTile(
                          key: ValueKey('bg-style-${style.name}'),
                          background: bg,
                          style: style,
                          chosen: bg.style == style,
                          onTap: () => set(bg.copyWith(style: style)),
                        ),
                    ],
                  ),
                  if (bg.style != PaperStyle.plain) ...[
                    const PanelLabel('Size', top: 14),
                    PanelSlider(
                      key: const ValueKey('bg-size'),
                      value: bg.size,
                      min: PageBackground.minSize,
                      max: PageBackground.maxSize,
                      valueLabel: '${bg.size.round()} px',
                      onChanged: (v) => set(bg.copyWith(size: v)),
                    ),
                    const PanelLabel('Line color', top: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _AutoChip(
                        on: bg.lineColour == null,
                        onTap: () => set(bg.copyWith(autoLines: true)),
                      ),
                    ),
                    ColourEditor(
                      keyPrefix: 'bg-line',
                      colours: lineColours,
                      colour: bg.lineColourShown,
                      onColour: (c, _) =>
                          page.value = page.value.copyWith(lineColour: c),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const ValueKey('bg-every-page'),
                      onPressed: onEveryPage,
                      style: ButtonStyle(
                        backgroundColor: const WidgetStatePropertyAll(
                          BoardedColors.panelRaised,
                        ),
                        foregroundColor: const WidgetStatePropertyAll(
                          BoardedColors.onPanel,
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      child: const Text('Use on every page'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// "Auto": the lines follow the page colour.
class _AutoChip extends StatelessWidget {
  const _AutoChip({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: Tooltip(
      message: 'Lines follow the page color',
      child: InkWell(
        key: const ValueKey('bg-line-auto'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: on ? BoardedColors.panelRaised : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: on ? BoardedColors.accent : const Color(0xFF3A3C42),
            ),
          ),
          child: Text(
            'Auto',
            style: TextStyle(
              color: on ? BoardedColors.accent : BoardedColors.onPanel,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    ),
  );
}

/// One paper style, shown as a small piece of the page in its colours.
class _StyleTile extends StatelessWidget {
  const _StyleTile({
    super.key,
    required this.background,
    required this.style,
    required this.chosen,
    required this.onTap,
  });

  final PageBackground background;
  final PaperStyle style;
  final bool chosen;
  final VoidCallback onTap;

  /// A size and zoom that show each style well in a small tile.
  static (double, double) preview(PaperStyle style) => switch (style) {
    PaperStyle.graph => (40, 1),
    PaperStyle.handwriting => (16, 0.5),
    PaperStyle.isometric => (28, 0.5),
    _ => (20, 0.5),
  };

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    label: style.label,
    child: Tooltip(
      message: style.label,
      excludeFromSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 56,
          height: 42,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: chosen ? BoardedColors.accent : const Color(0xFF3A3C42),
              width: chosen ? 2 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: CustomPaint(
              painter: _PaperPreview(
                PageBackground(
                  colour: background.colour,
                  style: style,
                  size: preview(style).$1,
                  lineColour: background.lineColour,
                ),
                preview(style).$2,
                MediaQuery.devicePixelRatioOf(context),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PaperPreview extends CustomPainter {
  _PaperPreview(this.background, this.scale, this.dpr);

  final PageBackground background;
  final double scale, dpr;

  @override
  void paint(Canvas canvas, Size size) {
    // The first line a few pixels in from the edge.
    const inset = 4.0;
    canvas
      ..scale(scale)
      ..translate(inset / scale, inset / scale);
    paintPaper(
      canvas,
      Rect.fromLTWH(
        -inset / scale,
        -inset / scale,
        size.width / scale,
        size.height / scale,
      ),
      scale,
      background,
      dpr: dpr,
    );
  }

  @override
  bool shouldRepaint(_PaperPreview old) =>
      old.background != background || old.scale != scale || old.dpr != dpr;
}
