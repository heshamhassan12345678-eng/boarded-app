import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'floating_window.dart';

/// One to three dice, rolled with a short tumble, and their total.
class DiceWindow extends StatefulWidget {
  const DiceWindow({super.key, this.random});

  /// Tests may pass a seeded one.
  final math.Random? random;

  @override
  State<DiceWindow> createState() => _DiceWindowState();
}

class _DiceWindowState extends State<DiceWindow> {
  late final math.Random _random = widget.random ?? math.Random();
  List<int> _values = [6];
  Timer? _tumble;
  int _frames = 0;

  bool get _rolling => _tumble != null;

  @override
  void dispose() {
    _tumble?.cancel();
    super.dispose();
  }

  void _count(int n) {
    if (_rolling) return;
    setState(() => _values = [for (var i = 0; i < n; i++) 6]);
  }

  void _roll() {
    if (_rolling) return;
    _frames = 0;
    _tumble = Timer.periodic(const Duration(milliseconds: 70), (t) {
      setState(() {
        _values = [for (final _ in _values) _random.nextInt(6) + 1];
        if (++_frames >= 8) {
          t.cancel();
          _tumble = null;
        }
      });
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Text(
            'Dice',
            style: TextStyle(color: BoardedColors.onPanelMuted, fontSize: 13),
          ),
          const SizedBox(width: 10),
          for (var n = 1; n <= 3; n++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: SizedBox(
                width: 40,
                child: WindowButton(
                  key: ValueKey('dice-count-$n'),
                  label: '$n',
                  height: 32,
                  fontSize: 15,
                  colour: _values.length == n
                      ? BoardedColors.accent
                      : BoardedColors.panelRaised,
                  textColour: _values.length == n
                      ? Colors.white
                      : BoardedColors.onPanel,
                  onTap: () => _count(n),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < _values.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: DieFace(
                key: ValueKey('dice-face-$i'),
                value: _values[i],
                size: 68,
              ),
            ),
        ],
      ),
      SizedBox(
        height: 30,
        child: Center(
          child: _values.length > 1 && !_rolling
              ? Text(
                  'Total ${_values.reduce((a, b) => a + b)}',
                  key: const ValueKey('dice-total'),
                  style: const TextStyle(
                    color: BoardedColors.onPanel,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : null,
        ),
      ),
      WindowButton(
        key: const ValueKey('dice-roll'),
        label: 'Roll',
        colour: BoardedColors.accent,
        textColour: Colors.white,
        onTap: _rolling ? null : _roll,
      ),
    ],
  );
}

/// A white die showing [value] (1 to 6).
class DieFace extends StatelessWidget {
  const DieFace({super.key, required this.value, this.size = 64});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Die showing $value',
    child: CustomPaint(size: Size.square(size), painter: _DiePainter(value)),
  );
}

class _DiePainter extends CustomPainter {
  _DiePainter(this.value);

  final int value;

  // Pip spots on a 3 x 3 grid: 0 1 2 / 3 4 5 / 6 7 8.
  static const _spots = {
    1: [4],
    2: [2, 6],
    3: [2, 4, 6],
    4: [0, 2, 6, 8],
    5: [0, 2, 4, 6, 8],
    6: [0, 2, 3, 5, 6, 8],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final face = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(s * 0.18),
    );
    canvas
      ..drawRRect(face, Paint()..color = const Color(0xFFFAFAFA))
      ..drawRRect(
        face.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x33000000),
      );
    final pip = Paint()..color = const Color(0xFF202124);
    for (final spot in _spots[value] ?? const <int>[]) {
      final x = [0.27, 0.5, 0.73][spot % 3] * s;
      final y = [0.27, 0.5, 0.73][spot ~/ 3] * s;
      canvas.drawCircle(Offset(x, y), s * 0.085, pip);
    }
  }

  @override
  bool shouldRepaint(_DiePainter old) => old.value != value;
}
