import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/timing/kst.dart';
import '../../data/ticket.dart';
import '../design/ramp.dart';
import '../design/tokens.dart';
import 'prose.dart';
import 'ticket_shape.dart';

/// 티켓북에 남는 티켓.
///
/// 잡은 표에는 해가 떠 있고, 놓친 표에는 아직 해가 뜨지 않았습니다. 그림은 티켓마다
/// 다르고, 같은 티켓은 언제나 같은 그림입니다.
class StubCard extends StatelessWidget {
  const StubCard({
    super.key,
    required this.stub,
    required this.width,
    this.stamp = 1,
    this.tear = 0,
    this.compact = false,
  });

  final Stub stub;
  final double width;

  /// 도장이 찍힌 정도(0~1).
  final double stamp;

  /// 뜯어진 정도(0~1).
  final double tear;
  final bool compact;

  static double heightFor(double width, {bool compact = false}) =>
      width * (compact ? 1.42 : 1.36);

  /// 뜯는 선의 높이.
  static double cutFor(double width, {bool compact = false}) =>
      heightFor(width, compact: compact) * (compact ? .56 : .60);

  @override
  Widget build(BuildContext context) {
    final height = heightFor(width, compact: compact);
    final cut = cutFor(width, compact: compact);
    final body = _body(context, height, cut);
    if (tear == 0) return body;
    // 선을 따라 위아래로 갈라집니다.
    Widget half(Rect clip, Offset move, double turn) => Transform.translate(
          offset: move * tear,
          child: Transform.rotate(
            angle: turn * tear,
            child: ClipPath(clipper: _TornClipper(clip, cut), child: body),
          ),
        );
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          half(Rect.fromLTRB(0, cut, width, height), const Offset(5, 20), .055),
          half(Rect.fromLTRB(0, 0, width, cut), const Offset(-2, -8), -.018),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, double height, double cut) {
    final opened = instantOf(stub.openedAtUs);
    final t = opened.inKst;
    final colors = AppColors.of(context);
    final unit = width / 100;
    return Semantics(
      label: '${stub.title}, ${stub.place == stub.title ? '' : '${stub.place}, '}'
          '${t.year}년 ${t.month}월 ${t.day}일, ${stub.success ? '성공' : '놓침'}',
      child: ExcludeSemantics(
        child: Container(
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            shape: TicketBorder(
                cut: cut, radius: unit * 9, notch: unit * 3.4),
            color: Beam.paper,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: cut - 1,
                child: CustomPaint(
                  painter: StubArt(stub),
                  // 해가 하얘서 겹치면 읽히지 않으므로 하늘에 찍습니다.
                  child: stub.success && stamp > 0
                      ? Align(
                          alignment: const Alignment(0, -.62),
                          child: _Stamp(progress: stamp, unit: unit),
                        )
                      : null,
                ),
              ),
              Perforation(
                  color: colors.isDark
                      ? AppColors.dark.background
                      : AppColors.light.background,
                  inset: unit * 6),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      unit * 8, unit * 5, unit * 8, unit * 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          keepWords(stub.title),
                          semanticsLabel: stub.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                          style: AppText.heading.copyWith(
                            fontSize: unit * (compact ? 8.8 : 7.2),
                            height: 1.25,
                            color: const Color(0xFFF4F5FA),
                          ),
                        ),
                      ),
                      Text(
                        '${two(t.year % 100)}.${two(t.month)}.${two(t.day)}  '
                        '${clockLabel(opened)}',
                        textScaler: TextScaler.noScaling,
                        style: AppText.digits(unit * (compact ? 6.8 : 5.4),
                            weight: 560,
                            width: 92,
                            color: const Color(0xFFA6ABBE)),
                      ),
                      // 이름을 적지 않은 표는 제목이 곧 예매처입니다.
                      if (stub.place != stub.title)
                        Text(
                          stub.place,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                          style: AppText.caption.copyWith(
                            fontSize: unit * (compact ? 6.2 : 4.9),
                            color: const Color(0xFF878DA2),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({required this.progress, required this.unit});

  final double progress;
  final double unit;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: (progress * 2.4).clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: -.13,
          child: Transform.scale(
            scale: 1 + 1.3 * math.pow(1 - progress, 2),
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: unit * 4.4, vertical: unit * 2.4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(unit * 3.2),
                border: Border.all(
                    color: const Color(0xF2FFFFFF), width: unit * 1.1),
              ),
              child: Text(
                'ALL CLEAR',
                textScaler: TextScaler.noScaling,
                style: AppText.digits(unit * 8.2,
                        weight: 900, width: 130, color: const Color(0xF2FFFFFF))
                    .copyWith(letterSpacing: unit * .5, height: 1),
              ),
            ),
          ),
        ),
      );
}

/// 뜯긴 자리는 구멍 때문에 오톨도톨합니다.
class _TornClipper extends CustomClipper<Path> {
  const _TornClipper(this.rect, this.cut);

  final Rect rect;
  final double cut;

  @override
  Path getClip(Size size) {
    const pitch = 7.0;
    final upper = rect.top < cut;
    final path = Path();
    final edge = Path()..moveTo(0, cut);
    var x = 0.0;
    var down = true;
    while (x < size.width) {
      edge.quadraticBezierTo(
          x + pitch / 4, cut + (down ? 1.6 : -1.6), x + pitch / 2, cut);
      x += pitch / 2;
      down = !down;
    }
    path.addPath(edge, Offset.zero);
    if (upper) {
      path
        ..lineTo(size.width + 40, -40)
        ..lineTo(-40, -40);
    } else {
      path
        ..lineTo(size.width + 40, size.height + 40)
        ..lineTo(-40, size.height + 40);
    }
    return path..close();
  }

  @override
  bool shouldReclip(_TornClipper old) => old.rect != rect || old.cut != cut;
}

/// 티켓마다 하나뿐인 해돋이 그림.
class StubArt extends CustomPainter {
  StubArt(this.stub) : _random = math.Random(stub.id.hashCode ^ 0x5bd1e995);

  final Stub stub;
  final math.Random _random;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // 햇무리가 뜯는 선 아래까지 번지지 않게 합니다.
    canvas.clipRect(rect);
    final line = size.height * .74;
    final site = Color(stub.color ?? 0xFF4F6BF0);
    final x = size.width * (.28 + .44 * _random.nextDouble());
    final turn = _random.nextDouble();
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    const ink = Beam.ink;

    if (stub.success) {
      final top = mix(mix(site, Beam.colors[1], .35), ink, .42);
      final middle = mix(Beam.colors[2], site, .2 * turn);
      const glow = Color(0xFFFFD8C2);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = Ramp.linear(
            rect.topCenter,
            Offset(rect.center.dx, line),
            [top, middle, mix(Beam.colors[3], glow, .4), glow],
            const [0, .52, .86, 1],
          ),
      );
      final r = size.width * (.18 + .05 * turn);
      final center = Offset(x, line - r * .26);
      canvas
        ..drawCircle(
          center,
          r * 2.6,
          Paint()
            ..shader = Ramp.radial(center, r * 2.6, const [
              Color(0x99FFF3E6),
              Color(0x00FFF3E6),
            ]),
        )
        ..drawCircle(
          center,
          r,
          Paint()
            ..shader = Ramp.linear(
              center.translate(0, -r),
              center.translate(0, r),
              const [Color(0xFFFFFFFF), Color(0xFFFFE3CF)],
            ),
        );
      _ground(canvas, size, line, mix(middle, ink, .62), mix(top, ink, .5));
      // 물에 비친 햇빛.
      final reflection = Paint()..color = const Color(0xCCFFE9DA);
      for (var i = 0; i < 5; i++) {
        final y = line + (size.height - line) * (.12 + .19 * i);
        final w = r * (1.75 - .3 * i) * (.8 + .4 * _random.nextDouble());
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(x + (_random.nextDouble() - .5) * r * .3, y),
                width: w,
                height: size.height * .014),
            const Radius.circular(9),
          ),
          reflection..color = Color.fromRGBO(255, 233, 218, .82 - .14 * i),
        );
      }
      return;
    }

    // 놓친 표: 해가 선 바로 아래에서 기다립니다.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = Ramp.linear(
          rect.topCenter,
          Offset(rect.center.dx, line),
          [ink, mix(ink, site, .12), mix(ink, Beam.colors[1], .42)],
          const [0, .6, 1],
        ),
    );
    for (var i = 0; i < 22; i++) {
      final at = Offset(_random.nextDouble() * size.width,
          _random.nextDouble() * line * .72);
      canvas.drawCircle(
          at,
          size.width * (.003 + .004 * _random.nextDouble()),
          Paint()
            ..color =
                Color.fromRGBO(255, 255, 255, .2 + .5 * _random.nextDouble()));
    }
    final under = Offset(x, line + size.width * .04);
    canvas.drawCircle(
      under,
      size.width * .42,
      Paint()
        ..shader = Ramp.radial(under, size.width * .42, [
          Beam.colors[0].withValues(alpha: .38),
          Beam.colors[0].withValues(alpha: 0),
        ]),
    );
    _ground(canvas, size, line, const Color(0xFF12141D), ink);
  }

  void _ground(Canvas canvas, Size size, double line, Color near, Color far) {
    final rect = Rect.fromLTRB(0, line, size.width, size.height);
    canvas
      ..drawRect(
          rect,
          Paint()
            ..shader =
                Ramp.linear(rect.topCenter, rect.bottomCenter, [near, far]))
      ..drawRect(
          Rect.fromLTWH(0, line - .6, size.width, 1.2),
          Paint()
            ..color = Color.fromRGBO(255, 255, 255, stub.success ? .8 : .28));
  }

  @override
  bool shouldRepaint(StubArt old) =>
      old.stub.id != stub.id || old.stub.result != stub.result;
}
