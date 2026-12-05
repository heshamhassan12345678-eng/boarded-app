import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'calculator_engine.dart';
import 'floating_window.dart';

/// A scientific calculator (degrees by default, as at school).
class CalculatorWindow extends StatefulWidget {
  const CalculatorWindow({super.key});

  @override
  State<CalculatorWindow> createState() => _CalculatorWindowState();
}

class _CalculatorWindowState extends State<CalculatorWindow> {
  /// What has been typed, one key at a time (so ⌫ takes back a whole "sin(").
  final List<String> _typed = [];
  bool _degrees = true;

  /// The display shows an answer: a digit starts a new sum, an operator goes on.
  bool _answered = false;
  String _lastSum = '';
  String? _error;

  static const _rows = [
    ['DEG', '(', ')', '%', 'AC'],
    ['sin', 'cos', 'tan', '^', '⌫'],
    ['√', '7', '8', '9', '÷'],
    ['x²', '4', '5', '6', '×'],
    ['log', '1', '2', '3', '−'],
    ['ln', '0', '.', 'π', '+'],
    ['e', '!', '='],
  ];
  static const _operators = {'÷', '×', '−', '+', '^', '%', '(', ')', '!'};
  static const _functions = {'sin', 'cos', 'tan', 'log', 'ln', '√'};

  String get _expression => _typed.join();

  /// The answer so far while typing (blank while the sum is unfinished).
  String get _preview {
    if (_typed.isEmpty) return '0';
    try {
      return formatResult(evaluate(_expression, degrees: _degrees));
    } on CalcError {
      return '';
    }
  }

  void _press(String key) {
    setState(() {
      _error = null;
      switch (key) {
        case 'DEG':
          _degrees = !_degrees;
        case 'AC':
          _typed.clear();
          _answered = false;
        case '⌫':
          if (_answered) {
            _typed.clear();
            _answered = false;
          } else if (_typed.isNotEmpty) {
            _typed.removeLast();
          }
        case '=':
          if (_typed.isEmpty) return;
          try {
            final answer = formatResult(
              evaluate(_expression, degrees: _degrees),
            );
            _lastSum = '$_expression =';
            _typed
              ..clear()
              ..add(answer);
            _answered = true;
          } on CalcError catch (e) {
            _error = e.message;
          }
        default:
          final continues =
              _operators.contains(key) && key != '(' || key == 'x²';
          if (_answered && !continues) _typed.clear();
          _answered = false;
          _typed.add(switch (key) {
            'x²' => '^2',
            _ when _functions.contains(key) => '$key(',
            _ => key,
          });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = _answered ? _lastSum : _expression;
    final result = _error ?? (_answered ? _expression : _preview);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: const Color(0xFF15161A),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                children: [
                  Text(
                    _degrees ? 'DEG' : 'RAD',
                    style: const TextStyle(
                      color: BoardedColors.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      top.isEmpty ? ' ' : top,
                      key: const ValueKey('calc-expression'),
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: BoardedColors.onPanelMuted,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                height: 46,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    result.isEmpty ? ' ' : result,
                    key: const ValueKey('calc-result'),
                    style: _error != null
                        ? const TextStyle(color: alertRed, fontSize: 22)
                        : bigDigits(size: 34),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final row in _rows)
          Row(
            children: [
              for (final key in row)
                Expanded(
                  flex: key == '=' ? 3 : 1,
                  child: Padding(
                    padding: const EdgeInsets.all(2.5),
                    child: WindowButton(
                      key: ValueKey('calc-$key'),
                      label: switch (key) {
                        'DEG' => _degrees ? 'DEG' : 'RAD',
                        '⌫' => 'Delete',
                        _ => key,
                      },
                      icon: key == '⌫' ? 'backspace' : null,
                      height: 40,
                      fontSize: key.length > 2 ? 14 : 18,
                      colour: switch (key) {
                        '=' => BoardedColors.accent,
                        _ when RegExp(r'^[0-9.]$').hasMatch(key) =>
                          BoardedColors.panelRaised,
                        _ => WindowButton.operatorColour,
                      },
                      textColour: switch (key) {
                        '=' => Colors.white,
                        'AC' || '⌫' => alertRed,
                        _ => BoardedColors.onPanel,
                      },
                      onTap: () => _press(key),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
