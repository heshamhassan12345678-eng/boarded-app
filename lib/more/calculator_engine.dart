import 'dart:math' as math;

/// A mistake in what was typed, with a short message for the display.
class CalcError implements Exception {
  const CalcError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Works out [expression] as typed on the calculator.
///
/// Understands + − × ÷ (and * /), ^ (right to left), brackets, √, sin cos tan,
/// asin acos atan, log (base 10), ln, π, e, ! and %, and reads "2π", "3sin(30)"
/// and "(1+2)(3+4)" as multiplication. Angles are in degrees unless [degrees] is false.
double evaluate(String expression, {bool degrees = true}) {
  final value = _Parser(_tokenize(expression), degrees).parse();
  if (value.isNaN) throw const CalcError('No answer');
  if (value.isInfinite) throw const CalcError('Too big');
  return value;
}

/// The answer as the display shows it: at most 10 significant digits, no float
/// noise, a real minus sign, and powers of ten for very big or very small numbers.
String formatResult(double value) {
  if (value.isNaN || value.isInfinite) throw const CalcError('No answer');
  if (value.abs() < 1e-12) return '0';
  final sign = value < 0 ? '−' : '';
  final a = value.abs();
  if (a >= 1e12 || a < 1e-6) {
    final parts = a.toStringAsExponential(9).split('e');
    final exponent = int.parse(parts[1]);
    return '$sign${_trimZeros(parts[0])}×10^${exponent < 0 ? '−${-exponent}' : exponent}';
  }
  final rounded = double.parse(a.toStringAsPrecision(10));
  if (rounded == rounded.roundToDouble()) {
    return '$sign${rounded.toStringAsFixed(0)}';
  }
  return '$sign${rounded.toString()}';
}

String _trimZeros(String number) {
  if (!number.contains('.')) return number;
  var s = number.replaceFirst(RegExp(r'0+$'), '');
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return s;
}

enum _Kind { number, op, open, close, bang, percent, function, constant }

class _Token {
  const _Token(this.kind, this.text, [this.value = 0]);

  final _Kind kind;
  final String text;
  final double value;

  bool get startsValue =>
      kind == _Kind.number ||
      kind == _Kind.open ||
      kind == _Kind.function ||
      kind == _Kind.constant;
}

const _functions = ['asin', 'acos', 'atan', 'sin', 'cos', 'tan', 'log', 'ln'];

List<_Token> _tokenize(String input) {
  final s = input
      .replaceAll('−', '-')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .toLowerCase();
  final tokens = <_Token>[];
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c.trim().isEmpty) {
      i++;
      continue;
    }
    if (RegExp(r'[0-9.]').hasMatch(c)) {
      final match = RegExp(r'[0-9.]+').matchAsPrefix(s, i)!;
      final text = match.group(0)!;
      final value = '.'.allMatches(text).length > 1 || text == '.'
          ? null
          : double.tryParse(text);
      if (value == null) throw const CalcError('Check the number');
      tokens.add(_Token(_Kind.number, text, value));
      i = match.end;
      continue;
    }
    switch (c) {
      case '+' || '-' || '*' || '/' || '^':
        tokens.add(_Token(_Kind.op, c));
      case '(':
        tokens.add(const _Token(_Kind.open, '('));
      case ')':
        tokens.add(const _Token(_Kind.close, ')'));
      case '!':
        tokens.add(const _Token(_Kind.bang, '!'));
      case '%':
        tokens.add(const _Token(_Kind.percent, '%'));
      case 'π':
        tokens.add(const _Token(_Kind.constant, 'π', math.pi));
      case '√':
        tokens.add(const _Token(_Kind.function, 'sqrt'));
      default:
        final name = _functions.where((f) => s.startsWith(f, i)).firstOrNull;
        if (name != null) {
          tokens.add(_Token(_Kind.function, name));
          i += name.length;
          continue;
        }
        if (s.startsWith('pi', i)) {
          tokens.add(const _Token(_Kind.constant, 'π', math.pi));
          i += 2;
          continue;
        }
        if (c == 'e') {
          tokens.add(const _Token(_Kind.constant, 'e', math.e));
        } else {
          throw CalcError('Unknown sign "$c"');
        }
    }
    i++;
  }
  return tokens;
}

class _Parser {
  _Parser(this._tokens, this._degrees);

  final List<_Token> _tokens;
  final bool _degrees;
  int _at = 0;

  _Token? get _peek => _at < _tokens.length ? _tokens[_at] : null;

  bool _isOp(String op) => _peek?.kind == _Kind.op && _peek!.text == op;

  double parse() {
    final value = _expression();
    if (_peek != null) {
      throw CalcError(
        _peek!.kind == _Kind.close ? 'Too many brackets' : 'Check the sum',
      );
    }
    return value;
  }

  // expression := term (("+" | "-") term)*
  double _expression() {
    var value = _term();
    while (_isOp('+') || _isOp('-')) {
      final op = _tokens[_at++].text;
      final right = _term();
      value = op == '+' ? value + right : value - right;
    }
    return value;
  }

  // term := unary (("*" | "/") unary | power)*      (a value right after a value multiplies)
  double _term() {
    var value = _unary();
    while (true) {
      if (_isOp('*') || _isOp('/')) {
        final op = _tokens[_at++].text;
        final right = _unary();
        if (op == '/' && right == 0) throw const CalcError("Can't divide by 0");
        value = op == '*' ? value * right : value / right;
      } else if (_peek?.startsValue ?? false) {
        value *= _power();
      } else {
        return value;
      }
    }
  }

  // unary := ("-" | "+") unary | power
  double _unary() {
    if (_isOp('-')) {
      _at++;
      return -_unary();
    }
    if (_isOp('+')) {
      _at++;
      return _unary();
    }
    return _power();
  }

  // power := postfix ("^" unary)?      (so 2^3^2 = 2^9 and −2^2 = −4)
  double _power() {
    final base = _postfix();
    if (_isOp('^')) {
      _at++;
      return math.pow(base, _unary()).toDouble();
    }
    return base;
  }

  // postfix := primary ("!" | "%")*
  double _postfix() {
    var value = _primary();
    while (_peek?.kind == _Kind.bang || _peek?.kind == _Kind.percent) {
      value = _tokens[_at++].kind == _Kind.bang
          ? _factorial(value)
          : value / 100;
    }
    return value;
  }

  double _primary() {
    final token = _peek;
    if (token == null) throw const CalcError('Something is missing');
    _at++;
    switch (token.kind) {
      case _Kind.number || _Kind.constant:
        return token.value;
      case _Kind.open:
        final value = _expression();
        if (_peek?.kind != _Kind.close) {
          throw const CalcError('Close the bracket');
        }
        _at++;
        return value;
      case _Kind.function:
        // sin(30)^2 is (sin 30)^2; a sign may come first: sin −30.
        final argument = _isOp('-') || _isOp('+') ? _unary() : _postfix();
        return _apply(token.text, argument);
      default:
        throw const CalcError('Check the sum');
    }
  }

  double _apply(String name, double x) {
    final toRadians = _degrees ? math.pi / 180 : 1.0;
    double angleOut(double radians) =>
        _degrees ? radians * 180 / math.pi : radians;
    switch (name) {
      case 'sqrt':
        if (x < 0) throw const CalcError('No root of a negative');
        return math.sqrt(x);
      case 'sin':
        return math.sin(x * toRadians);
      case 'cos':
        return math.cos(x * toRadians);
      case 'tan':
        if (_degrees && (x - 90) % 180 == 0) {
          throw const CalcError('No answer');
        }
        return math.tan(x * toRadians);
      case 'asin':
        return angleOut(math.asin(x));
      case 'acos':
        return angleOut(math.acos(x));
      case 'atan':
        return angleOut(math.atan(x));
      case 'log':
        if (x <= 0) throw const CalcError('No answer');
        return math.log(x) / math.ln10;
      case 'ln':
        if (x <= 0) throw const CalcError('No answer');
        return math.log(x);
    }
    throw CalcError('Unknown $name');
  }

  static double _factorial(double x) {
    if (x < 0 || x != x.roundToDouble()) {
      throw const CalcError('! needs a whole number');
    }
    if (x > 170) throw const CalcError('Too big');
    var result = 1.0;
    for (var i = 2; i <= x; i++) {
      result *= i;
    }
    return result;
  }
}
