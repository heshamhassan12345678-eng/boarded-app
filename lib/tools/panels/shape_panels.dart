import 'package:material_ui/material_ui.dart';

import '../../drawing/items.dart';
import '../../theme.dart';
import '../../widgets/controls.dart';
import '../tool.dart';
import 'panel_parts.dart';
import 'style_controls.dart';

/// "Choose shape to add" (concept), with two tabs: the shapes, in groups that
/// fold (Basic shapes open at first), and their style: line colour, weight,
/// solid / dashed / dotted, and the fill's colour and opacity.
class ShapePanel extends StatefulWidget {
  const ShapePanel({super.key, required this.tools, required this.onChosen});

  final ToolController tools;
  final VoidCallback onChosen;

  @override
  State<ShapePanel> createState() => _ShapePanelState();
}

class _ShapePanelState extends State<ShapePanel> {
  bool _styleTab = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.tools,
    builder: (context, _) => ToolPanel(
      width: 288,
      children: [
        Row(
          children: [
            _Tab(
              key: const ValueKey('shape-tab-shapes'),
              label: 'Shapes',
              chosen: !_styleTab,
              onTap: () => setState(() => _styleTab = false),
            ),
            const SizedBox(width: 6),
            _Tab(
              key: const ValueKey('shape-tab-style'),
              label: 'Style',
              chosen: _styleTab,
              onTap: () => setState(() => _styleTab = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.62,
          ),
          child: SingleChildScrollView(child: _styleTab ? _style() : _shapes()),
        ),
      ],
    ),
  );

  Widget _shapes() {
    final tools = widget.tools;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in ShapeGroup.values) ...[
          _GroupHeader(
            key: ValueKey('shape-group-${group.name}'),
            group: group,
            open: tools.openShapeGroups.contains(group),
            onTap: () => tools.toggleShapeGroup(group),
          ),
          if (tools.openShapeGroups.contains(group))
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final shape in ShapeTool.inGroup(group))
                  _ShapeCell(
                    key: ValueKey('shape-${shape.name}'),
                    shape: shape,
                    chosen: tools.shape == shape,
                    onTap: () {
                      tools.shape = shape;
                      widget.onChosen();
                    },
                  ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _style() {
    final tools = widget.tools;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PanelLabel('Line color'),
        ColourEditor(
          keyPrefix: 'shape-colour',
          colours: ToolController.styleColours,
          colour: tools.shapeColor,
          onColour: (c, _) => tools.shapeColor = c,
          onEyedropper: () => tools.startEyedropper(
            (c) => tools.shapeColor = c.withValues(alpha: tools.shapeColor.a),
          ),
        ),
        const PanelLabel('Weight', top: 12),
        PanelSlider(
          key: const ValueKey('shape-weight'),
          value: tools.shapeWidth,
          min: ToolController.minShapeWidth,
          max: ToolController.maxShapeWidth,
          valueLabel: '${tools.shapeWidth.round()} px',
          onChanged: (v) => tools.shapeWidth = v,
        ),
        const PanelLabel('Line', top: 12),
        LineStyleChoice(
          keyPrefix: 'shape-line',
          value: tools.shapeLine,
          onPick: (v) => tools.shapeLine = v,
        ),
        const PanelLabel('Fill', top: 12),
        FillToggle(
          chipKey: const ValueKey('shape-fill'),
          on: tools.shapeFilled,
          onTap: () => tools.shapeFilled = !tools.shapeFilled,
        ),
        if (tools.shapeFilled) ...[
          const SizedBox(height: 8),
          ColourEditor(
            keyPrefix: 'shape-fill-colour',
            colours: ToolController.styleColours,
            colour: tools.shapeFillColor,
            onColour: (c, _) => tools.shapeFillColor = c,
            onEyedropper: () => tools.startEyedropper(
              (c) => tools.shapeFillColor = c.withValues(
                alpha: tools.shapeFillColor.a,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      selected: chosen,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: chosen ? BoardedColors.panelRaised : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: chosen ? BoardedColors.accent : BoardedColors.onPanel,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    ),
  );
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    super.key,
    required this.group,
    required this.open,
    required this.onTap,
  });

  final ShapeGroup group;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: open,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                group.label,
                style: const TextStyle(
                  color: BoardedColors.onPanel,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            AnimatedRotation(
              turns: open ? 0.5 : 0,
              duration: const Duration(milliseconds: 150),
              child: const SymbolIcon('size_down', size: 20),
            ),
          ],
        ),
      ),
    ),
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
          width: 44,
          height: 40,
          decoration: BoxDecoration(
            color: chosen ? const Color(0xFF253A63) : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: CustomPaint(
              size: const Size(28, 24),
              painter: ItemPicture(shapeIcon(shape)),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The shape as its panel icon: the real shape, drawn small in white.
BoardItem shapeIcon(ShapeTool shape) {
  const box = Rect.fromLTRB(2, 3, 26, 21);
  final kind = shape.kind;
  if (kind == null) {
    return LineItem(
      a: box.bottomLeft,
      b: box.topRight,
      color: BoardedColors.onPanel,
      width: 1.8,
      end: shape.end,
      curve: shape.curve,
      elbow: shape.elbow,
    );
  }
  return ShapeItem(
    kind: kind,
    a: box.topLeft,
    b: box.bottomRight,
    color: BoardedColors.onPanel,
    width: 1.6,
    fill: shape.solid ? BoardedColors.onPanel : null,
    line: shape.lineStyle ?? LineStyle.solid,
  );
}

/// Arrow settings (concept: "Thickness", "Tip", "Color"): the tip at each end,
/// solid / dashed / dotted, and the colour.
class ArrowPanel extends StatelessWidget {
  const ArrowPanel({super.key, required this.tools});

  final ToolController tools;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tools,
    builder: (context, _) => ToolPanel(
      width: 264,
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
        const PanelLabel('Start', top: 12),
        TipChoice(
          keyPrefix: 'arrow-start',
          value: tools.arrowStart,
          atStart: true,
          onPick: (v) => tools.arrowStart = v,
        ),
        const PanelLabel('End', top: 12),
        TipChoice(
          keyPrefix: 'arrow-end',
          value: tools.arrowEnd,
          onPick: (v) => tools.arrowEnd = v,
        ),
        const PanelLabel('Line', top: 12),
        LineStyleChoice(
          keyPrefix: 'arrow-line',
          value: tools.arrowLine,
          onPick: (v) => tools.arrowLine = v,
        ),
        const PanelLabel('Color', top: 12),
        ColourEditor(
          keyPrefix: 'arrow-colour',
          colours: ToolController.arrowColours,
          colour: tools.arrowColor,
          onColour: (c, _) => tools.arrowColor = c,
          onEyedropper: () => tools.startEyedropper(
            (c) => tools.arrowColor = c.withValues(alpha: tools.arrowColor.a),
          ),
        ),
      ],
    ),
  );
}
