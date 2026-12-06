import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';
import 'panels/panel_parts.dart';
import 'tool.dart';

/// Next to the eraser (concept: "Choose from the three eraser types"). Choosing a
/// type closes the panel; the size slider below works on the chosen eraser (the
/// lasso eraser has no size).
class EraserPanel extends StatelessWidget {
  const EraserPanel({super.key, required this.tools, required this.onChosen});

  final ToolController tools;
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tools,
    builder: (context, _) {
      final mode = tools.eraserMode, size = tools.eraserSizeOf(mode);
      return Pill(
        padding: const EdgeInsets.all(6),
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final m in EraserMode.values)
                _Option(
                  key: ValueKey('eraser-mode-${m.name}'),
                  mode: m,
                  chosen: mode == m,
                  onTap: () {
                    tools.eraserMode = m;
                    onChosen();
                  },
                ),
              if (size != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
                  child: SizedBox(
                    width: 220,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const PanelLabel('Size'),
                        PanelSlider(
                          key: const ValueKey('eraser-size'),
                          value: size,
                          min: ToolController.minEraserSize,
                          max: ToolController.maxEraserSize,
                          valueLabel: '${size.round()} px',
                          onChanged: (v) => tools.setEraserSize(mode, v),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.mode,
    required this.chosen,
    required this.onTap,
  });

  final EraserMode mode;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    selected: chosen,
    label: mode.label,
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: chosen ? BoardedColors.panelRaised : null,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              mode.label,
              style: TextStyle(
                color: chosen ? BoardedColors.accent : BoardedColors.onPanel,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              mode.detail,
              style: const TextStyle(
                color: BoardedColors.onPanelMuted,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Next to the select tool (concept: "Choose from lasso select or part select").
class SelectPanel extends StatelessWidget {
  const SelectPanel({super.key, required this.tools, required this.onChosen});

  final ToolController tools;
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context) => Pill(
    padding: const EdgeInsets.all(6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (mode, icon) in const [
          (SelectMode.lasso, 'lasso'),
          (SelectMode.part, 'select'),
        ])
          Padding(
            padding: const EdgeInsets.all(2),
            child: Tooltip(
              message: mode.label,
              child: InkWell(
                key: ValueKey('select-mode-${mode.name}'),
                borderRadius: BorderRadius.circular(9),
                onTap: () {
                  tools.selectMode = mode;
                  onChosen();
                },
                child: Container(
                  width: 42,
                  height: 38,
                  decoration: BoxDecoration(
                    color: tools.selectMode == mode
                        ? BoardedColors.panelRaised
                        : null,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Center(
                    child: SymbolIcon(
                      icon,
                      color: tools.selectMode == mode
                          ? BoardedColors.accent
                          : BoardedColors.onPanel,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
