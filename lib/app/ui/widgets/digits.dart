import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../design/tokens.dart';

/// 숫자의 생김새. 폭과 굵기를 연속으로 바꿀 수 있습니다.
@immutable
class DigitStyle {
  const DigitStyle({
    this.width = 88,
    this.weight = 560,
    this.color = const Color(0xFFFFFFFF),
  });

  final double width;
  final double weight;
  final Color color;

  static DigitStyle lerp(DigitStyle a, DigitStyle b, double t) => DigitStyle(
        width: a.width + (b.width - a.width) * t,
        weight: a.weight + (b.weight - a.weight) * t,
        color: Color.lerp(a.color, b.color, t)!,
      );
}

/// 매 프레임 바뀌는 숫자를 가볍게 그립니다.
///
/// 글자 하나하나를 한 번만 조판해 두고 자리만 옮겨 찍으므로, 120Hz 화면에서도 글자
/// 조판 비용이 들지 않습니다.
class DigitCanvas {
  final LinkedHashMap<(String, int, int, int, int), TextPainter> _cache =
      LinkedHashMap();

  static const _limit = 120;

  TextPainter _glyph(String char, double size, DigitStyle style) {
    // 눈에 띄지 않는 차이는 같은 글자로 보아 다시 조판하지 않습니다.
    final key = (
      char,
      (size * 2).round(),
      style.width.round(),
      (style.weight / 8).round(),
      style.color.toARGB32(),
    );
    final cached = _cache.remove(key);
    if (cached != null) return _cache[key] = cached;
    final painter = TextPainter(
      text: TextSpan(
        text: char,
        style: AppText.digits(
          key.$2 / 2,
          width: key.$3.toDouble(),
          weight: key.$4 * 8.0,
          height: 1,
          color: style.color,
        ).copyWith(letterSpacing: 0),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (_cache.length >= _limit) {
      _cache.remove(_cache.keys.first)!.dispose();
    }
    return _cache[key] = painter;
  }

  /// 글자 사이. 굵을수록 벌려야 서로 붙지 않습니다.
  static double _tracking(String text, DigitStyle style) {
    if (_letters.hasMatch(text)) return .02;
    return -.018 + .020 * ((style.weight - 600) / 300).clamp(0.0, 1.0);
  }

  static final _letters = RegExp('[A-Za-z]');

  double measure(String text, double size, DigitStyle style) {
    final gap = size * _tracking(text, style);
    var width = -gap;
    for (final char in text.split('')) {
      width += _glyph(char, size, style).width + gap;
    }
    return width;
  }

  /// [box]에 가득 차는 글자 크기.
  double fit(String text, Size box, DigitStyle style, {double max = 1000}) {
    final at100 = measure(text, 100, style);
    // 숫자의 실제 높이는 글자 크기의 0.71배입니다.
    return math.min(max, math.min(box.width / at100 * 100, box.height / .74));
  }

  void paint(
    Canvas canvas,
    String text,
    Offset center,
    double size,
    DigitStyle style,
  ) {
    final gap = size * _tracking(text, style);
    var x = center.dx - measure(text, size, style) / 2;
    // 1은 왼쪽으로 삐친 획 때문에 혼자 있으면 왼쪽으로 쏠려 보입니다.
    if (text == '1') x += size * .05;
    for (final char in text.split('')) {
      final glyph = _glyph(char, size, style);
      final top = center.dy - glyph.height / 2 - size * .008;
      // 쌍점은 숫자 높이의 한가운데로 올립니다.
      final lift = char == ':' ? size * .085 : 0.0;
      glyph.paint(canvas, Offset(x, top - lift));
      x += glyph.width + gap;
    }
  }

  void dispose() {
    for (final painter in _cache.values) {
      painter.dispose();
    }
    _cache.clear();
  }
}

/// 매 프레임 값을 읽되, 글자가 바뀔 때만 다시 그리는 글.
class TickingText extends StatefulWidget {
  const TickingText(
    this.read, {
    super.key,
    required this.style,
    this.textAlign,
    this.semantics,
  });

  final String Function() read;
  final TextStyle style;
  final TextAlign? textAlign;
  final String? semantics;

  @override
  State<TickingText> createState() => _TickingTextState();
}

class _TickingTextState extends State<TickingText>
    with SingleTickerProviderStateMixin {
  late String _text = widget.read();
  late final Ticker _ticker = createTicker((_) {
    final next = widget.read();
    if (next != _text) setState(() => _text = next);
  });

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void didUpdateWidget(TickingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _text = widget.read();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
        _text,
        maxLines: 1,
        softWrap: false,
        textAlign: widget.textAlign,
        style: widget.style,
        semanticsLabel: widget.semantics,
      );
}
