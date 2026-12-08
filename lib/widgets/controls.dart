import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A Material Symbols icon from assets/icons, drawn in one colour.
class SymbolIcon extends StatelessWidget {
  const SymbolIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color = BoardedColors.onPanel,
  });

  final String name;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// The dark rounded container used for every floating control.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: BoardedColors.panel,
    elevation: 3,
    shadowColor: const Color(0x66000000),
    borderRadius: BorderRadius.circular(12),
    child: Padding(padding: padding, child: child),
  );
}

/// An icon button for the dark controls; dimmed when [onPressed] is null.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });

  final String icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: tooltip,
    icon: SymbolIcon(
      icon,
      size: 22,
      color: onPressed == null
          ? BoardedColors.onPanelMuted
          : BoardedColors.onPanel,
    ),
  );
}

/// Bottom left: how far the board is zoomed in or out.
class ZoomPill extends StatelessWidget {
  const ZoomPill({super.key, required this.zoom, this.onReset});

  final double zoom;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Pill(
    padding: EdgeInsets.zero,
    child: Semantics(
      label: 'Zoom',
      button: onReset != null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onReset,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Text(
            '${(zoom * 100).round()}%',
            key: const ValueKey('zoom-label'),
            style: const TextStyle(
              color: BoardedColors.onPanel,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Bottom left, next to the zoom: undo, redo and delete everything.
class UndoRedoPill extends StatelessWidget {
  const UndoRedoPill({super.key, this.onUndo, this.onRedo, this.onClearAll});

  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  /// Asks, then deletes everything on the page (null: the page is empty).
  final VoidCallback? onClearAll;

  @override
  Widget build(BuildContext context) => Pill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PillButton(
          key: const ValueKey('undo'),
          icon: 'undo',
          tooltip: 'Undo',
          onPressed: onUndo,
        ),
        PillButton(
          key: const ValueKey('redo'),
          icon: 'redo',
          tooltip: 'Redo',
          onPressed: onRedo,
        ),
        PillButton(
          key: const ValueKey('clear-all'),
          icon: 'delete',
          tooltip: 'Delete everything',
          onPressed: onClearAll,
        ),
      ],
    ),
  );
}

/// Asks before everything on the page (or every note on the PDF, when [pdf])
/// is deleted. True when the answer is yes.
Future<bool> confirmClearAll(BuildContext context, {bool pdf = false}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('clear-all-dialog'),
      title: Text(
        pdf
            ? 'Delete all notes on this PDF?'
            : 'Delete everything on this page?',
      ),
      content: const Text('Undo brings it back.'),
      actions: [
        TextButton(
          key: const ValueKey('clear-all-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('clear-all-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFD93025),
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete everything'),
        ),
      ],
    ),
  );
  return yes ?? false;
}
