import 'dart:math' as math;

import 'package:boarded/more/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

double calc(String expression, {bool degrees = true}) =>
    evaluate(expression, degrees: degrees);

void main() {
  group('evaluate', () {
    test('order of operations', () {
      expect(calc('2+3×4'), 14);
      expect(calc('(2+3)×4'), 20);
      expect(calc('10−4−3'), 3);
      expect(calc('100÷10÷5'), 2);
      expect(calc('2*3/4'), 1.5);
    });

    test('powers go right to left and bind tighter than minus', () {
      expect(calc('2^3^2'), 512);
      expect(calc('−2^2'), -4);
      expect(calc('2^−1'), 0.5);
      expect(calc('(−2)^2'), 4);
    });

    test('roots, logs, factorial, percent', () {
      expect(calc('√(16)'), 4);
      expect(calc('√16+1'), 5);
      expect(calc('log(1000)'), closeTo(3, 1e-12));
      expect(calc('ln(e)'), closeTo(1, 1e-12));
      expect(calc('5!'), 120);
      expect(calc('50%'), 0.5);
      expect(calc('200×15%'), 30);
    });

    test('trigonometry in degrees (school default) and radians', () {
      expect(calc('sin(30)'), closeTo(0.5, 1e-12));
      expect(calc('cos(60)'), closeTo(0.5, 1e-12));
      expect(calc('tan(45)'), closeTo(1, 1e-12));
      expect(calc('sin(π÷2)', degrees: false), closeTo(1, 1e-12));
      expect(calc('sin(30)^2+cos(30)^2'), closeTo(1, 1e-12));
    });

    test('π, e and implied multiplication', () {
      expect(calc('2π'), closeTo(2 * math.pi, 1e-12));
      expect(calc('2(3+1)'), 8);
      expect(calc('(1+2)(3+4)'), 21);
      expect(calc('3sin(30)'), closeTo(1.5, 1e-12));
      expect(calc('2e'), closeTo(2 * math.e, 1e-12));
    });

    test('decimals and a leading point', () {
      expect(calc('0.1+0.2'), closeTo(0.3, 1e-12));
      expect(calc('.5×4'), 2);
    });

    test('mistakes are reported, not guessed', () {
      for (final bad in [
        '',
        '2+',
        '(2+3',
        '2+3)',
        '5÷0',
        '√(−1)',
        '3.4.5',
        '(−1)!',
        'sin',
        '×2',
      ]) {
        expect(() => calc(bad), throwsA(isA<CalcError>()), reason: bad);
      }
    });
  });

  group('formatResult', () {
    test('drops float noise and trailing zeros', () {
      expect(formatResult(0.1 + 0.2), '0.3');
      expect(formatResult(math.sin(math.pi)), '0');
      expect(formatResult(2.5000), '2.5');
      expect(formatResult(-4), '−4');
      expect(formatResult(1 / 3), '0.3333333333');
    });

    test('very big and very small numbers use powers of ten', () {
      expect(formatResult(6.02e23), '6.02×10^23');
      expect(formatResult(1.5e-9), '1.5×10^−9');
    });
  });
}
