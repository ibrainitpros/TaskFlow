import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Result of evaluating `=` on the calculator, including any vault signal.
class CalculatorEqualsResult {
  const CalculatorEqualsResult({
    required this.displayValue,
    this.vaultPin,
    this.changeFromPin,
    this.changeToPin,
  });

  final String displayValue;
  final String? vaultPin;
  final String? changeFromPin;
  final String? changeToPin;
}

/// Compact calculator facade for vault PIN commands.
class CalculatorUnlockSheet extends StatefulWidget {
  const CalculatorUnlockSheet({
    super.key,
    this.title = 'Calculator',
    this.onEquals,
  });

  final String title;
  final Future<bool> Function(CalculatorEqualsResult result)? onEquals;

  static Future<void> show(
    BuildContext context, {
    String title = 'Calculator',
    Future<bool> Function(CalculatorEqualsResult result)? onEquals,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => CalculatorUnlockSheet(
        title: title,
        onEquals: onEquals,
      ),
    );
  }

  @override
  State<CalculatorUnlockSheet> createState() => _CalculatorUnlockSheetState();
}

class _CalculatorUnlockSheetState extends State<CalculatorUnlockSheet> {
  final _engine = _CalculatorEngine();
  bool _busy = false;

  Future<void> _onKey(_CalcKey key) async {
    if (_busy) return;

    if (key == _CalcKey.equals) {
      final result = _engine.pressEquals();
      setState(() {});

      final handler = widget.onEquals;
      if (handler == null) return;

      setState(() => _busy = true);
      var shouldClose = false;
      try {
        shouldClose = await handler(result);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      if (shouldClose && mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    setState(() => _engine.press(key));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final scheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  _engine.display,
                  maxLines: 1,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _CalcPad(onKey: _onKey, enabled: !_busy),
          ],
        ),
      ),
    );
  }
}

enum _CalcKey {
  clear,
  sign,
  percent,
  divide,
  seven,
  eight,
  nine,
  multiply,
  four,
  five,
  six,
  subtract,
  one,
  two,
  three,
  add,
  zero,
  decimal,
  equals,
}

class _CalcPad extends StatelessWidget {
  const _CalcPad({required this.onKey, this.enabled = true});

  final Future<void> Function(_CalcKey key) onKey;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget btn(
      String label,
      _CalcKey key, {
      Color? bg,
      Color? fg,
      int flex = 1,
    }) {
      return Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Material(
            color: bg ?? scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: enabled
                  ? () {
                      HapticFeedback.selectionClick();
                      onKey(key);
                    }
                  : null,
              child: SizedBox(
                height: 52,
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                      color: fg ?? scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final opBg = scheme.primaryContainer;
    final opFg = scheme.onPrimaryContainer;
    final fnBg = scheme.secondaryContainer;
    final fnFg = scheme.onSecondaryContainer;

    return Column(
      children: [
        Row(
          children: [
            btn('AC', _CalcKey.clear, bg: fnBg, fg: fnFg),
            btn('±', _CalcKey.sign, bg: fnBg, fg: fnFg),
            btn('%', _CalcKey.percent, bg: fnBg, fg: fnFg),
            btn('÷', _CalcKey.divide, bg: opBg, fg: opFg),
          ],
        ),
        Row(
          children: [
            btn('7', _CalcKey.seven),
            btn('8', _CalcKey.eight),
            btn('9', _CalcKey.nine),
            btn('×', _CalcKey.multiply, bg: opBg, fg: opFg),
          ],
        ),
        Row(
          children: [
            btn('4', _CalcKey.four),
            btn('5', _CalcKey.five),
            btn('6', _CalcKey.six),
            btn('−', _CalcKey.subtract, bg: opBg, fg: opFg),
          ],
        ),
        Row(
          children: [
            btn('1', _CalcKey.one),
            btn('2', _CalcKey.two),
            btn('3', _CalcKey.three),
            btn('+', _CalcKey.add, bg: opBg, fg: opFg),
          ],
        ),
        Row(
          children: [
            btn('0', _CalcKey.zero, flex: 2),
            btn('.', _CalcKey.decimal),
            btn('=', _CalcKey.equals, bg: scheme.primary, fg: scheme.onPrimary),
          ],
        ),
      ],
    );
  }
}

enum _Op { add, subtract, multiply, divide, percent }

class _CalculatorEngine {
  String _display = '0';
  double? _accumulator;
  _Op? _pendingOp;
  bool _freshInput = true;
  bool _error = false;
  String _rawOperand = '0';
  String? _leftRaw;
  _Op? _leftOp;

  String get display => _display;

  void press(_CalcKey key) {
    if (_error && key != _CalcKey.clear) return;

    switch (key) {
      case _CalcKey.clear:
        _reset();
      case _CalcKey.sign:
        _toggleSign();
      case _CalcKey.percent:
        _setOp(_Op.percent);
      case _CalcKey.divide:
        _setOp(_Op.divide);
      case _CalcKey.multiply:
        _setOp(_Op.multiply);
      case _CalcKey.subtract:
        _setOp(_Op.subtract);
      case _CalcKey.add:
        _setOp(_Op.add);
      case _CalcKey.decimal:
        _inputDecimal();
      case _CalcKey.zero:
        _inputDigit('0');
      case _CalcKey.one:
        _inputDigit('1');
      case _CalcKey.two:
        _inputDigit('2');
      case _CalcKey.three:
        _inputDigit('3');
      case _CalcKey.four:
        _inputDigit('4');
      case _CalcKey.five:
        _inputDigit('5');
      case _CalcKey.six:
        _inputDigit('6');
      case _CalcKey.seven:
        _inputDigit('7');
      case _CalcKey.eight:
        _inputDigit('8');
      case _CalcKey.nine:
        _inputDigit('9');
      case _CalcKey.equals:
        break;
    }
  }

  CalculatorEqualsResult pressEquals() {
    final pinCandidate = _vaultPinCandidate();
    final change = _changePinCandidate();

    final value = _evaluate();
    _display = _format(value);
    _accumulator = null;
    _pendingOp = null;
    _freshInput = true;
    _leftRaw = null;
    _leftOp = null;
    if (value == null) {
      _error = true;
      _display = 'Error';
      _rawOperand = '0';
      return const CalculatorEqualsResult(displayValue: 'Error');
    }
    _rawOperand = _stripTrailingZeros(value);
    return CalculatorEqualsResult(
      displayValue: _display,
      vaultPin: pinCandidate,
      changeFromPin: change?.$1,
      changeToPin: change?.$2,
    );
  }

  String? _vaultPinCandidate() {
    if (_pendingOp != null || _accumulator != null) return null;
    final digits = _rawOperand;
    if (RegExp(r'^\d{6,12}$').hasMatch(digits)) return digits;
    return null;
  }

  (String, String)? _changePinCandidate() {
    if (_leftOp != _Op.percent) return null;
    final left = _leftRaw;
    final right = _rawOperand;
    if (left == null) return null;
    if (!RegExp(r'^\d{6,12}$').hasMatch(left)) return null;
    if (!RegExp(r'^\d{6,12}$').hasMatch(right)) return null;
    return (left, right);
  }

  void _reset() {
    _display = '0';
    _rawOperand = '0';
    _accumulator = null;
    _pendingOp = null;
    _freshInput = true;
    _error = false;
    _leftRaw = null;
    _leftOp = null;
  }

  void _toggleSign() {
    if (_error) return;
    if (_rawOperand == '0' || _rawOperand == '0.') return;
    if (_rawOperand.startsWith('-')) {
      _rawOperand = _rawOperand.substring(1);
    } else {
      _rawOperand = '-$_rawOperand';
    }
    _display = _rawOperand;
    _freshInput = false;
  }

  void _setOp(_Op op) {
    if (_error) return;

    if (_pendingOp != null && !_freshInput) {
      final value = _evaluate();
      if (value == null) {
        _error = true;
        _display = 'Error';
        return;
      }
      _display = _format(value);
      _rawOperand = _stripTrailingZeros(value);
      _accumulator = value;
    } else {
      _accumulator = double.tryParse(_rawOperand) ?? 0;
    }

    _leftRaw = _rawOperand.replaceFirst(RegExp(r'^-'), '');
    if (!RegExp(r'^\d{6,12}$').hasMatch(_leftRaw!)) {
      _leftRaw = null;
    }
    _leftOp = op;
    _pendingOp = op;
    _freshInput = true;
  }

  void _inputDigit(String digit) {
    if (_error) return;
    if (_freshInput) {
      _rawOperand = digit;
      _freshInput = false;
    } else {
      if (_rawOperand.replaceFirst('-', '').replaceAll('.', '').length >= 12) {
        return;
      }
      if (_rawOperand == '0') {
        _rawOperand = digit;
      } else if (_rawOperand == '-0') {
        _rawOperand = '-$digit';
      } else {
        _rawOperand += digit;
      }
    }
    _display = _rawOperand;
  }

  void _inputDecimal() {
    if (_error) return;
    if (_freshInput) {
      _rawOperand = '0.';
      _freshInput = false;
    } else if (!_rawOperand.contains('.')) {
      _rawOperand += '.';
    }
    _display = _rawOperand;
  }

  double? _evaluate() {
    final current = double.tryParse(_rawOperand) ?? 0;
    if (_pendingOp == null || _accumulator == null) {
      return current;
    }

    final a = _accumulator!;
    final b = current;
    switch (_pendingOp!) {
      case _Op.add:
        return a + b;
      case _Op.subtract:
        return a - b;
      case _Op.multiply:
        return a * b;
      case _Op.divide:
        if (b == 0) return null;
        return a / b;
      case _Op.percent:
        if (b == 0) return null;
        return a % b;
    }
  }

  String _format(double? value) {
    if (value == null) return 'Error';
    if (value.isNaN || value.isInfinite) return 'Error';
    return _stripTrailingZeros(value);
  }

  String _stripTrailingZeros(double value) {
    if (value == value.roundToDouble() && value.abs() < 1e15) {
      return value.toInt().toString();
    }
    var s = value.toStringAsPrecision(12);
    if (s.contains('e') || s.contains('E')) {
      s = value.toString();
    }
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    }
    return s;
  }
}
