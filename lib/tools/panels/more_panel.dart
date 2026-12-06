import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../widgets/controls.dart';
import '../more_tools.dart';
import 'panel_parts.dart';

/// The 3-dot menu: classroom tools, and on computers the red Exit button.
class MorePanel extends StatelessWidget {
  const MorePanel({
    super.key,
    required this.onOpen,
    this.onExit,
    this.onBackground,
  });

  final ValueChanged<MoreTool> onOpen;

  /// Opens "Page background"; null when no board page is shown (PDF only).
  final VoidCallback? onBackground;

  /// Null on phones and tablets.
  final VoidCallback? onExit;

  static const Color exitRed = Color(0xFFE53935);

  @override
  Widget build(BuildContext context) => ToolPanel(
    width: 220,
    children: [
      for (final tool in MoreTool.values)
        _Entry(
          key: ValueKey('more-${tool.name}'),
          icon: tool.icon,
          label: tool.label,
          onTap: () => onOpen(tool),
        ),
      if (onBackground != null)
        _Entry(
          key: const ValueKey('more-background'),
          icon: 'background',
          label: 'Page background',
          onTap: onBackground!,
        ),
      if (onExit != null) ...[
        const SizedBox(height: 8),
        ExitButton(key: const ValueKey('exit-app'), onExit: onExit!),
      ],
    ],
  );
}

class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(10),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      child: Row(
        children: [
          SymbolIcon(icon, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: BoardedColors.onPanel,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The red Exit button (computers only).
class ExitButton extends StatelessWidget {
  const ExitButton({super.key, required this.onExit});

  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: onExit,
      icon: const SymbolIcon('close', size: 20, color: Colors.white),
      label: const Text('Exit Boarded'),
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(MorePanel.exitRed),
        foregroundColor: const WidgetStatePropertyAll(Colors.white),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 14),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
  );
}
