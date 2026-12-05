import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tools/panels/more_panel.dart';
import '../widgets/controls.dart';

/// The grey bar on the right edge of the board (concept: "Actions menu").
/// Tapping it, or swiping in from the right edge, opens [ActionsDrawer].
class ActionsHandle extends StatelessWidget {
  const ActionsHandle({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.36;
    return Semantics(
      key: const ValueKey('actions-handle'),
      container: true,
      button: true,
      label: 'Actions menu',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onOpen,
        child: SizedBox(
          width: 28,
          height: height,
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 6,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: BoardedColors.handle,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The actions menu sliding in from the right; the board dims behind it.
/// First item, from the concept: PDF mode (board -> PDF picker, PDF mode -> board).
class ActionsDrawer extends StatelessWidget {
  const ActionsDrawer({super.key, required this.onPdfMode, this.onExit});

  final VoidCallback onPdfMode;

  /// The red Exit button (computers only).
  final VoidCallback? onExit;

  @override
  Widget build(BuildContext context) => Drawer(
    width: 320,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.horizontal(left: Radius.circular(18)),
    ),
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Text(
              'Boarded',
              style: TextStyle(color: BoardedColors.onPanelMuted, fontSize: 13),
            ),
          ),
          _ActionTile(
            key: const ValueKey('action-pdf-mode'),
            icon: 'pdf',
            title: 'PDF mode',
            subtitle: 'Open a PDF and write on it',
            onTap: onPdfMode,
          ),
          if (onExit != null) ...[
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ExitButton(
                key: const ValueKey('action-exit'),
                onExit: onExit!,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    leading: SymbolIcon(icon),
    title: Text(
      title,
      style: const TextStyle(
        color: BoardedColors.onPanel,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(color: BoardedColors.onPanelMuted, fontSize: 13),
    ),
    onTap: onTap,
  );
}
