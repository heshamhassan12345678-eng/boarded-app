import 'package:material_ui/material_ui.dart';

import '../../drawing/items.dart';
import '../../theme.dart';
import '../tool.dart';
import 'colour_picker.dart';
import 'panel_parts.dart';

/// Text settings (concept: font, size, colour, B, I, U, S). They apply to new text
/// and to the text being typed.
class TextPanel extends StatelessWidget {
  const TextPanel({super.key, required this.tools});

  final ToolController tools;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tools,
    builder: (context, _) {
      final style = tools.textStyle;
      void set(TextItemStyle s) => tools.textStyle = s;
      final sizes = ToolController.textSizes;
      return ToolPanel(
        width: 224,
        children: [
          const PanelLabel('Font'),
          Row(
            children: [
              for (final (font, label) in const [
                (TextItemStyle.inter, 'Inter'),
                (TextItemStyle.system, 'System'),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _FontButton(
                      key: ValueKey('text-font-$label'),
                      label: label,
                      family: font == TextItemStyle.system ? null : font,
                      chosen: style.font == font,
                      onTap: () => set(tools.textStyle.copyWith(font: font)),
                    ),
                  ),
                ),
            ],
          ),
          const PanelLabel('Size', top: 12),
          Row(
            children: [
              ToggleChip(
                key: const ValueKey('text-size-down'),
                icon: 'size_down',
                tooltip: 'Smaller',
                on: false,
                onTap: () => set(
                  tools.textStyle.copyWith(
                    size: sizes.lastWhere(
                      (s) => s < tools.textStyle.size,
                      orElse: () => sizes.first,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  style.size.round().toString(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: BoardedColors.onPanel,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ToggleChip(
                key: const ValueKey('text-size-up'),
                icon: 'size_up',
                tooltip: 'Bigger',
                on: false,
                onTap: () => set(
                  tools.textStyle.copyWith(
                    size: sizes.firstWhere(
                      (s) => s > tools.textStyle.size,
                      orElse: () => sizes.last,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const PanelLabel('Style', top: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ToggleChip(
                key: const ValueKey('text-bold'),
                icon: 'bold',
                tooltip: 'Bold',
                on: style.bold,
                onTap: () =>
                    set(tools.textStyle.copyWith(bold: !tools.textStyle.bold)),
              ),
              ToggleChip(
                key: const ValueKey('text-italic'),
                icon: 'italic',
                tooltip: 'Italic',
                on: style.italic,
                onTap: () => set(
                  tools.textStyle.copyWith(italic: !tools.textStyle.italic),
                ),
              ),
              ToggleChip(
                key: const ValueKey('text-underline'),
                icon: 'underline',
                tooltip: 'Underline',
                on: style.underline,
                onTap: () => set(
                  tools.textStyle.copyWith(
                    underline: !tools.textStyle.underline,
                  ),
                ),
              ),
              ToggleChip(
                key: const ValueKey('text-strike'),
                icon: 'strike',
                tooltip: 'Strikethrough',
                on: style.strike,
                onTap: () => set(
                  tools.textStyle.copyWith(strike: !tools.textStyle.strike),
                ),
              ),
            ],
          ),
          const PanelLabel('Color', top: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var c = 0; c < ToolController.textColours.length; c++)
                Swatch(
                  key: ValueKey('text-colour-$c'),
                  colour: ToolController.textColours[c],
                  chosen: style.color == ToolController.textColours[c],
                  onTap: () => set(
                    tools.textStyle.copyWith(
                      color: ToolController.textColours[c],
                    ),
                  ),
                ),
              SquareIconButton(
                key: const ValueKey('text-colour-more'),
                icon: 'add',
                tooltip: 'Another color',
                onTap: () async {
                  final colour = await pickColour(context, style.color);
                  if (colour != null) {
                    set(tools.textStyle.copyWith(color: colour));
                  }
                },
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _FontButton extends StatelessWidget {
  const _FontButton({
    super.key,
    required this.label,
    required this.family,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final String? family;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: chosen ? BoardedColors.panelRaised : null,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: chosen ? BoardedColors.accent : const Color(0xFF3A3C42),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: family,
            color: chosen ? BoardedColors.accent : BoardedColors.onPanel,
            fontSize: 14,
          ),
        ),
      ),
    ),
  );
}
