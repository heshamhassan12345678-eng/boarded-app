import 'package:material_ui/material_ui.dart';

import '../palette.dart';
import '../tool.dart';
import 'colour_picker.dart';
import 'panel_parts.dart';

/// Pen and marker settings (concept: "Standard colors", "Custom colors", "Weight").
class InkPanel extends StatelessWidget {
  const InkPanel({super.key, required this.tool, required this.tools});

  /// [Tool.pen] or [Tool.marker].
  final Tool tool;
  final ToolController tools;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tools,
    builder: (context, _) {
      final pen = tool == Tool.pen;
      final standard = pen ? penColours : highlighterColours;
      final current = tools.colourOf(tool);
      return ToolPanel(
        children: [
          const PanelLabel('Standard colors'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < standard.length; i++)
                Swatch(
                  key: ValueKey('${tool.name}-colour-$i'),
                  colour: standard[i],
                  chosen: standard[i] == current.withValues(alpha: 1),
                  onTap: () => tools.setColourOf(
                    tool,
                    standard[i].withValues(alpha: current.a),
                  ),
                ),
            ],
          ),
          const PanelLabel('Custom colors', top: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SquareIconButton(
                key: const ValueKey('custom-add'),
                icon: 'add',
                tooltip: 'New color',
                onTap: () async {
                  final colour = await pickColour(
                    context,
                    current.withValues(alpha: 1),
                  );
                  if (colour == null) return;
                  tools
                    ..addCustomColour(colour)
                    ..setColourOf(tool, colour.withValues(alpha: current.a));
                },
              ),
              SquareIconButton(
                key: const ValueKey('custom-eyedropper'),
                icon: 'eyedropper',
                tooltip: 'Pick a color from the board',
                onTap: () {
                  tools.startEyedropper(
                    (c) => tools.setColourOf(
                      tool,
                      c.withValues(alpha: tools.colourOf(tool).a),
                    ),
                  );
                },
              ),
              for (var i = 0; i < tools.customColours.length; i++)
                Swatch(
                  key: ValueKey('custom-colour-$i'),
                  colour: tools.customColours[i],
                  chosen:
                      tools.customColours[i] == current.withValues(alpha: 1),
                  onTap: () => tools.setColourOf(
                    tool,
                    tools.customColours[i].withValues(alpha: current.a),
                  ),
                ),
            ],
          ),
          const PanelLabel('Weight', top: 14),
          PanelSlider(
            key: ValueKey('${tool.name}-weight'),
            value: pen ? tools.penWidth : tools.markerWidth,
            min: pen
                ? ToolController.minPenWidth
                : ToolController.minMarkerWidth,
            max: pen
                ? ToolController.maxPenWidth
                : ToolController.maxMarkerWidth,
            valueLabel:
                '${(pen ? tools.penWidth : tools.markerWidth).round()} px',
            onChanged: (v) => pen ? tools.penWidth = v : tools.markerWidth = v,
          ),
          const PanelLabel('Opacity', top: 14),
          PanelSlider(
            key: ValueKey('${tool.name}-opacity'),
            value: current.a * 100,
            min: 5,
            max: 100,
            valueLabel: '${(current.a * 100).round()}%',
            onChanged: (v) =>
                tools.setColourOf(tool, current.withValues(alpha: v / 100)),
          ),
        ],
      );
    },
  );
}
