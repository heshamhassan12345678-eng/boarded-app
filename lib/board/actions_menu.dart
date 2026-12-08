import 'package:flutter/gestures.dart';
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

/// One entry in the actions menu.
class BoardAction {
  const BoardAction({
    required this.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.mirrored = false,
  });

  final String key;
  final String icon;

  /// The icon drawn as its mirror image (the board on the other side).
  final bool mirrored;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

/// The actions menu sliding in from the right; the board dims behind it.
/// From the concept: PDF mode first (board -> PDF picker, PDF mode -> board);
/// then split screen, and what fits the mode the app is in.
class ActionsDrawer extends StatelessWidget {
  const ActionsDrawer({super.key, required this.actions, this.onExit});

  final List<BoardAction> actions;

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
          for (final a in actions)
            _ActionTile(
              key: ValueKey(a.key),
              icon: a.icon,
              title: a.title,
              subtitle: a.subtitle,
              onTap: a.onTap,
              mirrored: a.mirrored,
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
    this.mirrored = false,
  });

  final String icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool mirrored;

  @override
  Widget build(BuildContext context) => ListTile(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    leading: mirrored
        ? Transform.flip(flipX: true, child: SymbolIcon(icon))
        : SymbolIcon(icon),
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

/// The bar between the board and the PDF in split screen: drag it to change
/// how much room each side gets. It follows the finger from the first touch.
class SplitDivider extends StatefulWidget {
  const SplitDivider({super.key, required this.width, required this.onDrag});

  final double width;
  final ValueChanged<double> onDrag;

  @override
  State<SplitDivider> createState() => _SplitDividerState();
}

class _SplitDividerState extends State<SplitDivider> {
  double? _lastX;

  @override
  Widget build(BuildContext context) => Semantics(
    key: const ValueKey('split-divider'),
    label: 'Drag to resize',
    child: MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (d) => _lastX = d.globalPosition.dx,
        onHorizontalDragUpdate: (d) {
          final x = d.globalPosition.dx;
          widget.onDrag(x - (_lastX ?? x - d.delta.dx));
          _lastX = x;
        },
        onHorizontalDragEnd: (_) => _lastX = null,
        child: Container(
          width: widget.width,
          color: const Color(0xFFDADCE0),
          alignment: Alignment.center,
          child: Container(
            width: 4,
            height: 56,
            decoration: BoxDecoration(
              color: BoardedColors.handle,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    ),
  );
}
