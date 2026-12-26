import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 티켓 모양: 둥근 네모의 양옆(또는 위아래)을 반달로 파낸 모양.
class TicketBorder extends OutlinedBorder {
  const TicketBorder({
    super.side,
    required this.cut,
    this.radius = 28,
    this.notch = 11,
    this.axis = Axis.horizontal,
  });

  /// 뜯는 선의 자리. 양수면 위(왼쪽)에서, 음수면 아래(오른쪽)에서 잰 거리.
  final double cut;
  final double radius;
  final double notch;

  /// 뜯는 선의 방향.
  final Axis axis;

  double position(Size size) {
    final length = axis == Axis.horizontal ? size.height : size.width;
    return cut >= 0 ? cut : length + cut;
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final body = Path()
      ..addRSuperellipse(RSuperellipse.fromRectAndRadius(
          rect, Radius.circular(math.min(radius, rect.shortestSide / 2))));
    final at = position(rect.size);
    final holes = Path();
    for (final end in [0.0, 1.0]) {
      final center = axis == Axis.horizontal
          ? Offset(rect.left + rect.width * end, rect.top + at)
          : Offset(rect.left + at, rect.top + rect.height * end);
      holes.addOval(Rect.fromCircle(center: center, radius: notch));
    }
    return Path.combine(PathOperation.difference, body, holes);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(getOuterPath(rect), side.toPaint());
  }

  @override
  TicketBorder copyWith({BorderSide? side}) => TicketBorder(
        side: side ?? this.side,
        cut: cut,
        radius: radius,
        notch: notch,
        axis: axis,
      );

  @override
  ShapeBorder scale(double t) => TicketBorder(
        side: side.scale(t),
        cut: cut * t,
        radius: radius * t,
        notch: notch * t,
        axis: axis,
      );

  @override
  bool operator ==(Object other) =>
      other is TicketBorder &&
      other.cut == cut &&
      other.radius == radius &&
      other.notch == notch &&
      other.axis == axis &&
      other.side == side;

  @override
  int get hashCode => Object.hash(cut, radius, notch, axis, side);
}

/// 뜯는 선의 점선.
class Perforation extends StatelessWidget {
  const Perforation({
    super.key,
    required this.color,
    this.axis = Axis.horizontal,
    this.inset = 16,
  });

  final Color color;
  final Axis axis;
  final double inset;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: axis == Axis.horizontal
            ? const Size(double.infinity, 2)
            : const Size(2, double.infinity),
        painter: _PerforationPainter(color, axis, inset),
      );
}

class _PerforationPainter extends CustomPainter {
  const _PerforationPainter(this.color, this.axis, this.inset);

  final Color color;
  final Axis axis;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final horizontal = axis == Axis.horizontal;
    final length = (horizontal ? size.width : size.height) - inset * 2;
    if (length <= 0) return;
    const pitch = 8.0;
    final count = (length / pitch).floor();
    final start = inset + (length - count * pitch) / 2 + pitch / 2 - 1.5;
    for (var i = 0; i < count; i++) {
      final at = start + i * pitch;
      canvas.drawLine(
        horizontal ? Offset(at, 1) : Offset(1, at),
        horizontal ? Offset(at + 3, 1) : Offset(1, at + 3),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PerforationPainter old) =>
      old.color != color || old.axis != axis || old.inset != inset;
}
