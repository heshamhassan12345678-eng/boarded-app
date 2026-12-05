import 'package:material_ui/material_ui.dart';

import '../../drawing/item_painter.dart';
import '../../theme.dart';
import '../tool.dart';
import 'colour_picker.dart';
import 'panel_parts.dart';

/// "Choose shape to add" (concept): the grid of 12, "All shapes", and a fill switch.
/// Shapes are drawn in the pen's colour and weight.
class ShapePanel extends StatefulWidget {
  const ShapePanel({super.key, required this.tools, required this.onChosen});

  final ToolController tools;
  final VoidCallback onChosen;

  @override
  State<ShapePanel> createState() => _ShapePanelState();
}

class _ShapePanelState extends State<ShapePanel> {
  bool _all = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.tools,
    builder: (context, _) {
      final tools = widget.tools;
      Widget cell(ShapeTool shape) => _ShapeCell(
        key: ValueKey('shape-${shape.name}'),
        shape: shape,
        chosen: tools.shape == shape,
        onTap: () {
          tools.shape = shape;
          widget.onChosen();
        },
      );
      return ToolPanel(
        width: 212,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [for (final s in ShapeTool.grid) cell(s)],
          ),
          if (_all) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [for (final s in ShapeTool.more) cell(s)],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              ToggleChip(
                key: const ValueKey('shape-fill'),
                icon: 'fill',
                tooltip: 'Fill shapes',
                on: tools.shapeFilled,
                onTap: () => tools.shapeFilled = !tools.shapeFilled,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _all = !_all),
                  style: TextButton.styleFrom(
                    backgroundColor: BoardedColors.panelRaised,
                    foregroundColor: BoardedColors.accent,
                  ),
                  child: Text(_all ? 'Fewer shapes' : 'All shapes'),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _ShapeCell extends StatelessWidget {
  const _ShapeCell({
    super.key,
    required this.shape,
    required this.chosen,
    required this.onTap,
  });

  final ShapeTool shape;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    label: shape.label,
    child: Tooltip(
      message: shape.label,
      excludeFromSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 43,
          height: 40,
          decoration: BoxDecoration(
            color: chosen ? const Color(0xFF253A63) : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: CustomPaint(
              size: const Size(24, 24),
              painter: _ShapeIcon(shape),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ShapeIcon extends CustomPainter {
  _ShapeIcon(this.shape);

  final ShapeTool shape;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = BoardedColors.onPanel;
    final box = (Offset.zero & size).deflate(2.5);
    final kind = shape.kind;
    if (kind != null) {
      canvas.drawPath(shapePath(kind, box), paint);
      return;
    }
    final a = box.bottomLeft, b = box.topRight;
    final path = Path()..moveTo(a.dx, a.dy);
    if (shape.curve == 0) {
      path.lineTo(b.dx, b.dy);
    } else {
      path.quadraticBezierTo(
        box.topLeft.dx + 2,
        box.topLeft.dy + 2,
        b.dx,
        b.dy,
      );
    }
    canvas.drawPath(path, paint);
    if (shape.endTip) {
      final dir = shape.curve == 0
          ? b - a
          : b - (box.topLeft + const Offset(2, 2));
      final d = dir / dir.distance, n = Offset(-d.dy, d.dx);
      canvas.drawPath(
        Path()..addPolygon([b, b - d * 7 + n * 4, b - d * 7 - n * 4], true),
        Paint()..color = BoardedColors.onPanel,
      );
    }
  }

  @override
  bool shouldRepaint(_ShapeIcon old) => old.shape != shape;
}

/// Arrow settings (concept: "Thickness", "Tip", "Color").
class ArrowPanel extends StatelessWidget {
  const ArrowPanel({super.key, required this.tools});

  final ToolController tools;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tools,
    builder: (context, _) => ToolPanel(
      width: 212,
      children: [
        const PanelLabel('Thickness'),
        PanelSlider(
          key: const ValueKey('arrow-weight'),
          value: tools.arrowWidth,
          min: ToolController.minArrowWidth,
          max: ToolController.maxArrowWidth,
          valueLabel: '${tools.arrowWidth.round()} px',
          onChanged: (v) => tools.arrowWidth = v,
        ),
        const PanelLabel('Tip', top: 12),
        Row(
          children: [
            ToggleChip(
              key: const ValueKey('arrow-end'),
              icon: 'tip_end',
              tooltip: 'Arrow at the end',
              on: !tools.arrowBothEnds,
              onTap: () => tools.arrowBothEnds = false,
            ),
            const SizedBox(width: 8),
            ToggleChip(
              key: const ValueKey('arrow-both'),
              icon: 'tip_both',
              tooltip: 'Arrows at both ends',
              on: tools.arrowBothEnds,
              onTap: () => tools.arrowBothEnds = true,
            ),
          ],
        ),
        const PanelLabel('Color', top: 12),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i < ToolController.arrowColours.length; i++)
              Swatch(
                key: ValueKey('arrow-colour-$i'),
                colour: ToolController.arrowColours[i],
                chosen: tools.arrowColor == ToolController.arrowColours[i],
                onTap: () => tools.arrowColor = ToolController.arrowColours[i],
              ),
            if (!ToolController.arrowColours.contains(tools.arrowColor))
              Swatch(colour: tools.arrowColor, chosen: true, onTap: () {}),
            SquareIconButton(
              key: const ValueKey('arrow-colour-more'),
              icon: 'add',
              tooltip: 'Another color',
              onTap: () async {
                final colour = await pickColour(context, tools.arrowColor);
                if (colour != null) tools.arrowColor = colour;
              },
            ),
          ],
        ),
      ],
    ),
  );
}
