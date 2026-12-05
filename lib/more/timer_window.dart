import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'floating_window.dart';

/// mm:ss (h:mm:ss from an hour), with tenths of a second if asked.
String formatClock(Duration d, {bool tenths = false}) {
  String two(int v) => v.toString().padLeft(2, '0');
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final main = h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  return tenths ? '$main.${d.inMilliseconds % 1000 ~/ 100}' : main;
}

/// A countdown: pick the time, start, pause, reset; it rings and turns red at zero.
/// It only redraws a few times a second while running (light on the battery).
class TimerWindow extends StatefulWidget {
  const TimerWindow({super.key});

  @override
  State<TimerWindow> createState() => _TimerWindowState();
}

class _TimerWindowState extends State<TimerWindow> {
  static const _presets = [1, 3, 5, 10];
  static const _step = Duration(seconds: 30);
  static const _longest = Duration(minutes: 99);

  Duration _set = const Duration(minutes: 5);
  Duration _left = const Duration(minutes: 5);
  DateTime? _endsAt;
  Timer? _tick;
  bool _finished = false;

  bool get _running => _endsAt != null;
  bool get _fresh => !_running && !_finished && _left == _set;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _setTo(Duration d) {
    if (_running) return;
    setState(() {
      _set = d < _step ? _step : (d > _longest ? _longest : d);
      _left = _set;
      _finished = false;
    });
  }

  void _startOrPause() {
    setState(() {
      if (_running) {
        _left = _endsAt!.difference(clock.now());
        _endsAt = null;
        _tick?.cancel();
        return;
      }
      if (_finished) _left = _set;
      _finished = false;
      _endsAt = clock.now().add(_left);
      _tick = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _update(),
      );
    });
  }

  void _update() {
    final left = _endsAt!.difference(clock.now());
    setState(() {
      if (left > Duration.zero) {
        _left = left;
        return;
      }
      _tick?.cancel();
      _endsAt = null;
      _left = Duration.zero;
      _finished = true;
    });
    SystemSound.play(SystemSoundType.alert).catchError((_) {});
    HapticFeedback.heavyImpact().catchError((_) {});
  }

  void _reset() {
    _tick?.cancel();
    setState(() {
      _endsAt = null;
      _left = _set;
      _finished = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Show whole seconds rounded up: 4.2 s left reads 00:05, and 00:00 means done.
    final shown = Duration(seconds: (_left.inMilliseconds + 999) ~/ 1000);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _RoundButton(
              key: const ValueKey('timer-less'),
              label: '−',
              onTap: _fresh ? () => _setTo(_set - _step) : null,
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatClock(shown),
                  key: const ValueKey('timer-time'),
                  style: bigDigits(
                    size: 54,
                    colour: _finished ? alertRed : BoardedColors.onPanel,
                  ),
                ),
              ),
            ),
            _RoundButton(
              key: const ValueKey('timer-more'),
              label: '+',
              onTap: _fresh ? () => _setTo(_set + _step) : null,
            ),
          ],
        ),
        SizedBox(
          height: 26,
          child: Center(
            child: _finished
                ? const Text(
                    "Time's up!",
                    key: ValueKey('timer-done'),
                    style: TextStyle(
                      color: alertRed,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : null,
          ),
        ),
        Row(
          children: [
            for (final m in _presets)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(2.5),
                  child: WindowButton(
                    key: ValueKey('timer-preset-$m'),
                    label: '$m min',
                    fontSize: 14,
                    height: 34,
                    colour: _set == Duration(minutes: m)
                        ? WindowButton.operatorColour
                        : BoardedColors.panelRaised,
                    onTap: _running ? null : () => _setTo(Duration(minutes: m)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: WindowButton(
                key: const ValueKey('timer-start'),
                label: _running
                    ? 'Pause'
                    : (_fresh || _finished ? 'Start' : 'Resume'),
                colour: BoardedColors.accent,
                textColour: Colors.white,
                onTap: _startOrPause,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: WindowButton(
                key: const ValueKey('timer-reset'),
                label: 'Reset',
                onTap: _reset,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A stopwatch: start, pause, reset, in tenths of a second.
class StopwatchWindow extends StatefulWidget {
  const StopwatchWindow({super.key});

  @override
  State<StopwatchWindow> createState() => _StopwatchWindowState();
}

class _StopwatchWindowState extends State<StopwatchWindow> {
  Duration _before = Duration.zero;
  DateTime? _since;
  Timer? _tick;

  Duration get _elapsed =>
      _before +
      (_since == null ? Duration.zero : clock.now().difference(_since!));

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _startOrPause() {
    setState(() {
      if (_since != null) {
        _before = _elapsed;
        _since = null;
        _tick?.cancel();
      } else {
        _since = clock.now();
        _tick = Timer.periodic(
          const Duration(milliseconds: 100),
          (_) => setState(() {}),
        );
      }
    });
  }

  void _reset() {
    _tick?.cancel();
    setState(() {
      _before = Duration.zero;
      _since = null;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 76,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatClock(_elapsed, tenths: true),
              key: const ValueKey('stopwatch-time'),
              style: bigDigits(size: 54),
            ),
          ),
        ),
      ),
      Row(
        children: [
          Expanded(
            flex: 3,
            child: WindowButton(
              key: const ValueKey('stopwatch-start'),
              label: _since != null
                  ? 'Pause'
                  : (_before == Duration.zero ? 'Start' : 'Resume'),
              colour: BoardedColors.accent,
              textColour: Colors.white,
              onTap: _startOrPause,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 2,
            child: WindowButton(
              key: const ValueKey('stopwatch-reset'),
              label: 'Reset',
              onTap: _reset,
            ),
          ),
        ],
      ),
    ],
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 40,
    child: WindowButton(label: label, fontSize: 22, height: 40, onTap: onTap),
  );
}
