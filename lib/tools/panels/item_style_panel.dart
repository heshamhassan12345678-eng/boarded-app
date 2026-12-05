import 'package:material_ui/material_ui.dart';

import '../../drawing/items.dart';
import '../palette.dart';
import '../tool.dart';
import 'panel_parts.dart';
import 'style_controls.dart';

/// Changes the look of what is selected: every colour (with the eyedropper and
/// opacity), the line style, arrow tips and the fill. Only the parts that apply to
/// the selection are shown.
class ItemStylePanel extends StatelessWidget {
  const ItemStylePanel({
    super.key,
    required this.items,
    required this.onChange,
    required this.onEyedropper,
  });

  final Iterable<BoardItem> items;

  /// Applies [change] to every selected item; `done` is false while a slider is
  /// still moving (the change becomes one undo step when it is let go).
  final void Function(BoardItem Function(BoardItem item) change, bool done)
  onChange;

  /// Picks a colour from the board, then hands it to [apply].
  final void Function(ValueChanged<Color> apply) onEyedropper;

  @override
  Widget build(BuildContext context) {
    final ink = items.whereType<Stroke>().toList();
    final texts = items.whereType<TextItem>().toList();
    final notes = items.whereType<NoteItem>().toList();
    final shapes = items.whereType<ShapeItem>().toList();
    final lines = items.whereType<LineItem>().toList();
    final fillable = [
      for (final s in shapes)
        if (s.kind.fillable) s,
    ];
    final outlined = <BoardItem>[...shapes, ...lines];

    /// A colour section for one kind of item.
    List<Widget> colourSection({
      required String label,
      required String keyPrefix,
      required List<Color> colours,
      required Color current,
      required BoardItem Function(BoardItem item, Color colour) recolour,
      double top = 12,
    }) => [
      PanelLabel(label, top: top),
      ColourEditor(
        keyPrefix: keyPrefix,
        colours: colours,
        colour: current,
        onColour: (c, done) => onChange((i) => recolour(i, c), done),
        onEyedropper: () => onEyedropper(
          (c) => onChange(
            (i) => recolour(i, c.withValues(alpha: current.a)),
            true,
          ),
        ),
      ),
    ];

    final sections = <List<Widget>>[
      if (ink.isNotEmpty)
        colourSection(
          label: 'Ink color',
          keyPrefix: 'style-ink',
          colours: [...penColours.take(9), ...highlighterColours.take(1)],
          current: ink.first.color,
          recolour: (i, c) => i is Stroke ? i.copyWith(color: c) : i,
        ),
      if (texts.isNotEmpty)
        colourSection(
          label: 'Text color',
          keyPrefix: 'style-text',
          colours: ToolController.textColours,
          current: texts.first.style.color,
          recolour: (i, c) =>
              i is TextItem ? i.copyWith(style: i.style.copyWith(color: c)) : i,
        ),
      if (notes.isNotEmpty)
        colourSection(
          label: 'Note color',
          keyPrefix: 'style-note',
          colours: NoteItem.colours,
          current: notes.first.color,
          recolour: (i, c) => i is NoteItem ? i.copyWith(color: c) : i,
        ),
      if (outlined.isNotEmpty) ...[
        colourSection(
          label: 'Line color',
          keyPrefix: 'style-colour',
          colours: ToolController.styleColours,
          current: shapes.isNotEmpty ? shapes.first.color : lines.first.color,
          recolour: (i, c) => switch (i) {
            ShapeItem() => i.copyWith(color: c),
            LineItem() => i.copyWith(color: c),
            _ => i,
          },
        ),
        [
          const PanelLabel('Line', top: 12),
          LineStyleChoice(
            keyPrefix: 'style-line',
            value: shapes.isNotEmpty ? shapes.first.line : lines.first.line,
            onPick: (v) => onChange(
              (i) => switch (i) {
                ShapeItem() => i.copyWith(line: v),
                LineItem() => i.copyWith(line: v),
                _ => i,
              },
              true,
            ),
          ),
        ],
      ],
      if (lines.isNotEmpty)
        [
          const PanelLabel('Start', top: 12),
          TipChoice(
            keyPrefix: 'style-start',
            value: lines.first.start,
            atStart: true,
            onPick: (v) =>
                onChange((i) => i is LineItem ? i.copyWith(start: v) : i, true),
          ),
          const PanelLabel('End', top: 12),
          TipChoice(
            keyPrefix: 'style-end',
            value: lines.first.end,
            onPick: (v) =>
                onChange((i) => i is LineItem ? i.copyWith(end: v) : i, true),
          ),
        ],
      if (fillable.isNotEmpty)
        [
          const PanelLabel('Fill', top: 12),
          FillToggle(
            chipKey: const ValueKey('style-fill'),
            on: fillable.first.filled,
            onTap: () {
              final on = !fillable.first.filled;
              onChange(
                (i) => i is ShapeItem && i.kind.fillable
                    ? i.copyWith(
                        fill: on ? i.color.withValues(alpha: 0.25) : null,
                      )
                    : i,
                true,
              );
            },
          ),
          if (fillable.first.filled) ...[
            const SizedBox(height: 8),
            ColourEditor(
              keyPrefix: 'style-fill-colour',
              colours: ToolController.styleColours,
              colour: fillable.first.fill!,
              onColour: (c, done) => onChange(
                (i) =>
                    i is ShapeItem && i.kind.fillable ? i.copyWith(fill: c) : i,
                done,
              ),
              onEyedropper: () => onEyedropper(
                (c) => onChange(
                  (i) => i is ShapeItem && i.kind.fillable
                      ? i.copyWith(fill: c.withValues(alpha: i.fill?.a ?? 0.25))
                      : i,
                  true,
                ),
              ),
            ),
          ],
        ],
    ];
    if (sections.isEmpty) return const SizedBox.shrink();
    // The first section needs no space above it.
    final first = sections.first;
    if (first.first case PanelLabel(:final text)) {
      first[0] = PanelLabel(text);
    }
    return ToolPanel(
      width: 268,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final s in sections) ...s],
            ),
          ),
        ),
      ],
    );
  }
}
