import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';
import 'tool.dart';
import 'tool_tint.dart';

/// The vertical toolbar on the left, as drawn in the concept:
/// select, hand | pen, marker, eraser, ruler | text, shapes, arrow | more.
///
/// The pen, marker, eraser and ruler are pictures that run off the toolbar's
/// left edge. The chosen one grows a little; the pen and marker always show
/// their chosen colour.
class Toolbar extends StatelessWidget {
  const Toolbar({
    super.key,
    required this.tools,
    required this.onTap,
    required this.links,
    this.openPanel,
  });

  final ToolController tools;

  /// A tool was tapped (the board screen chooses it, or opens its panel).
  final ValueChanged<Tool> onTap;

  /// Where each tool's panel attaches.
  final Map<Tool, LayerLink> links;

  /// The tool whose panel is open: the ruler looks chosen while its panel is
  /// open, though the pen stays the tool that draws.
  final Tool? openPanel;

  static const double width = 52;
  static const double chosenScale = 1.18;

  /// The select arrow is drawn a fifth bigger than the other icons: at 24 px
  /// it looked small next to the hand and the tool pictures.
  static const double selectIconSize = 24 * 1.2;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tools,
      builder: (context, _) => Material(
        color: BoardedColors.panel,
        elevation: 3,
        shadowColor: const Color(0x66000000),
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: width,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _iconTool(Tool.select, 'select', size: selectIconSize),
                _iconTool(Tool.hand, 'hand'),
                const _Rule(),
                _artTool(
                  Tool.pen,
                  'pen',
                  ToolTint(tools.penColor.withValues(alpha: 1), penShading),
                ),
                _artTool(
                  Tool.marker,
                  'marker',
                  ToolTint(
                    tools.markerColor.withValues(alpha: 1),
                    markerShading,
                  ),
                ),
                _artTool(Tool.eraser, 'eraser', null),
                _artTool(Tool.ruler, 'ruler', null),
                _iconTool(Tool.text, 'text'),
                _iconTool(Tool.shapes, 'shapes'),
                _iconTool(Tool.arrow, 'arrow'),
                const _Rule(),
                _iconTool(Tool.more, 'more'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconTool(Tool tool, String icon, {double size = 24}) {
    final chosen = tools.tool == tool;
    return _anchored(
      tool,
      _ToolButton(
        tool: tool,
        chosen: chosen,
        onTap: () => onTap(tool),
        child: SizedBox(
          height: 40,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 38,
              height: 36,
              decoration: BoxDecoration(
                color: chosen ? BoardedColors.panelRaised : null,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: SymbolIcon(
                  icon,
                  size: size,
                  color: chosen ? BoardedColors.accent : BoardedColors.onPanel,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _artTool(Tool tool, String art, ToolTint? tint) {
    final chosen =
        tools.tool == tool || (tool == Tool.ruler && openPanel == tool);
    return _anchored(
      tool,
      _ToolButton(
        tool: tool,
        chosen: chosen,
        onTap: () => onTap(tool),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedScale(
              scale: chosen ? chosenScale : 1.0,
              alignment: Alignment.centerLeft,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutBack,
              child: SvgPicture(
                SvgAssetLoader(
                  'assets/tools/$art.svg',
                  // The pen and marker show their colour chosen or not.
                  colorMapper: tint,
                ),
                width: 40,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _anchored(Tool tool, Widget child) {
    final link = links[tool];
    return link == null
        ? child
        : CompositedTransformTarget(link: link, child: child);
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tool,
    required this.chosen,
    required this.onTap,
    required this.child,
  });

  final Tool tool;
  final bool chosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey('tool-${tool.name}'),
    container: true,
    button: true,
    selected: chosen,
    label: tool.label,
    child: Tooltip(
      message: tool.label,
      waitDuration: const Duration(milliseconds: 600),
      excludeFromSemantics: true,
      child: InkWell(onTap: onTap, child: child),
    ),
  );
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    color: const Color(0xFF3A3C42),
  );
}
