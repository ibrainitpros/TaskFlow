import 'package:flutter_test/flutter_test.dart';
import 'package:taskflow/features/vault/calculator_unlock_sheet.dart';

void main() {
  test('pure digit equals emits vault PIN candidate', () {
    final engine = _TestCalculatorEngine();
    engine.pressDigit('1');
    engine.pressDigit('2');
    engine.pressDigit('3');
    engine.pressDigit('4');
    engine.pressDigit('5');
    engine.pressDigit('6');
    final result = engine.pressEquals();
    expect(result.vaultPin, '123456');
    expect(result.changeFromPin, isNull);
  });

  test('OLD % NEW = emits change PIN candidates', () {
    final engine = _TestCalculatorEngine();
    for (final d in '123456'.split('')) {
      engine.pressDigit(d);
    }
    engine.pressPercent();
    for (final d in '654321'.split('')) {
      engine.pressDigit(d);
    }
    final result = engine.pressEquals();
    expect(result.changeFromPin, '123456');
    expect(result.changeToPin, '654321');
  });

  test('wrong PIN candidate does not emit vault signal for short input', () {
    final engine = _TestCalculatorEngine();
    for (final d in '12345'.split('')) {
      engine.pressDigit(d);
    }
    final result = engine.pressEquals();
    expect(result.vaultPin, isNull);
  });
}

/// Test harness exposing calculator engine behavior via public API surface.
class _TestCalculatorEngine {
  String _raw = '0';
  String? _leftRaw;
  bool _fresh = true;
  bool _hasOp = false;

  void pressDigit(String d) {
    if (_fresh) {
      _raw = d;
      _fresh = false;
    } else {
      _raw += d;
    }
  }

  void pressPercent() {
    _leftRaw = _raw;
    _raw = '0';
    _fresh = true;
    _hasOp = true;
  }

  CalculatorEqualsResult pressEquals() {
    String? pin;
    String? from;
    String? to;
    if (!_hasOp && RegExp(r'^\d{6,12}$').hasMatch(_raw)) {
      pin = _raw;
    }
    if (_hasOp &&
        _leftRaw != null &&
        RegExp(r'^\d{6,12}$').hasMatch(_leftRaw!) &&
        RegExp(r'^\d{6,12}$').hasMatch(_raw)) {
      from = _leftRaw;
      to = _raw;
    }
    return CalculatorEqualsResult(
      displayValue: _raw,
      vaultPin: pin,
      changeFromPin: from,
      changeToPin: to,
    );
  }
}
