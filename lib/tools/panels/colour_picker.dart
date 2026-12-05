import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// "+" in the custom colours: pick any colour by hue, then shade.
Future<Color?> pickColour(BuildContext context, Color start) =>
    showDialog<Color>(
      context: context,
      builder: (context) => _ColourPickerDialog(start: start),
    );

class _ColourPickerDialog extends StatefulWidget {
  const _ColourPickerDialog({required this.start});

  final Color start;

  @override
  State<_ColourPickerDialog> createState() => _ColourPickerDialogState();
}

class _ColourPickerDialogState extends State<_ColourPickerDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.start);

  @override
  void initState() {
    super.initState();
    // Black and white have no hue: start from a lively colour so the square shows something.
    if (_hsv.saturation < 0.05) _hsv = HSVColor.fromAHSV(1, 210, 0.8, 0.85);
  }

  String get _hex =>
      '#${_hsv.toColor().toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: BoardedColors.panel,
    title: const Text(
      'New color',
      style: TextStyle(color: BoardedColors.onPanel, fontSize: 18),
    ),
    content: SizedBox(
      width: 280,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Area(
            key: const ValueKey('picker-shade'),
            height: 170,
            painter: _ShadePainter(_hsv.hue),
            marker: Offset(_hsv.saturation, 1 - _hsv.value),
            onPick: (p) => setState(
              () => _hsv = _hsv.withSaturation(p.dx).withValue(1 - p.dy),
            ),
          ),
          const SizedBox(height: 14),
          _Area(
            key: const ValueKey('picker-hue'),
            height: 22,
            painter: const _HuePainter(),
            marker: Offset(_hsv.hue / 360, 0.5),
            onPick: (p) => setState(() => _hsv = _hsv.withHue(p.dx * 360)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _hsv.toColor(),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x33FFFFFF)),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                _hex,
                style: const TextStyle(
                  color: BoardedColors.onPanel,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _hsv.toColor()),
        child: const Text('Add color'),
      ),
    ],
  );
}

/// A touch area that reports positions as fractions (0..1) and shows a ring marker.
class _Area extends StatelessWidget {
  const _Area({
    super.key,
    required this.height,
    required this.painter,
    required this.marker,
    required this.onPick,
  });

  final double height;
  final CustomPainter painter;
  final Offset marker;
  final ValueChanged<Offset> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void pick(Offset local) => onPick(
        Offset(
          (local.dx / box.maxWidth).clamp(0.0, 1.0),
          (local.dy / height).clamp(0.0, 1.0),
        ),
      );
      return GestureDetector(
        onPanDown: (d) => pick(d.localPosition),
        onPanUpdate: (d) => pick(d.localPosition),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: CustomPaint(
            size: Size(box.maxWidth, height),
            painter: painter,
            foregroundPainter: _Ring(marker),
          ),
        ),
      );
    },
  );
}

class _ShadePainter extends CustomPainter {
  _ShadePainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas
      ..drawRect(r, Paint()..color = HSVColor.fromAHSV(1, hue, 1, 1).toColor())
      ..drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            colors: [Colors.white, Color(0x00FFFFFF)],
          ).createShader(r),
      )
      ..drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Colors.black],
          ).createShader(r),
      );
  }

  @override
  bool shouldRepaint(_ShadePainter old) => old.hue != hue;
}

class _HuePainter extends CustomPainter {
  const _HuePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: [
            for (var h = 0; h <= 360; h += 60)
              HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
          ],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_HuePainter old) => false;
}

class _Ring extends CustomPainter {
  _Ring(this.at);

  final Offset at;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(at.dx * size.width, at.dy * size.height);
    canvas
      ..drawCircle(
        c,
        8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.white,
      )
      ..drawCircle(
        c,
        9.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x66000000),
      );
  }

  @override
  bool shouldRepaint(_Ring old) => old.at != at;
}
