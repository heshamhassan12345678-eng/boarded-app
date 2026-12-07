import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tools/panels/panel_parts.dart';
import '../widgets/controls.dart';
import 'geometry_tool.dart';
import 'geometry_tools.dart';

/// The ruler button's panel: the geometry tools, each laid on the page or
/// taken away again with a tap. A tick marks the ones on the page.
class GeometryPanel extends StatelessWidget {
  const GeometryPanel({super.key, required this.tools, required this.onToggle});

  final GeometryTools tools;
  final ValueChanged<GeometryKind> onToggle;

  static String iconOf(GeometryKind kind) => switch (kind) {
    GeometryKind.ruler => 'ruler',
    GeometryKind.protractor => 'protractor',
    GeometryKind.setSquare45 || GeometryKind.setSquare60 => 'set_square',
    GeometryKind.compass => 'compass',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tools,
    builder: (context, _) => ToolPanel(
      width: 236,
      children: [
        for (final kind in GeometryKind.values)
          _Entry(
            key: ValueKey('geometry-${kind.name}'),
            kind: kind,
            onPage: tools.of(kind) != null,
            onTap: () => onToggle(kind),
          ),
      ],
    ),
  );
}

class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.kind,
    required this.onPage,
    required this.onTap,
  });

  final GeometryKind kind;
  final bool onPage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: onPage,
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Row(
          children: [
            SymbolIcon(
              GeometryPanel.iconOf(kind),
              size: 22,
              color: onPage ? BoardedColors.accent : BoardedColors.onPanel,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                kind.label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: BoardedColors.onPanel,
                  fontSize: 15,
                ),
              ),
            ),
            if (onPage)
              const SymbolIcon('check', size: 20, color: BoardedColors.accent),
          ],
        ),
      ),
    ),
  );
}
