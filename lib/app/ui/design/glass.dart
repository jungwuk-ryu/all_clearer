import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'shaders.dart';
import 'tokens.dart';

/// 유리를 얼마나 쓸지. 설정의 '투명 효과 줄이기'를 켜면 단색 표면이 됩니다.
class GlassPolicy extends InheritedWidget {
  const GlassPolicy({super.key, required this.reduced, required super.child});

  final bool reduced;

  static bool isReduced(BuildContext context) =>
      (context.dependOnInheritedWidgetOfExactType<GlassPolicy>()?.reduced ??
          false) ||
      MediaQuery.highContrastOf(context);

  @override
  bool updateShouldNotify(GlassPolicy oldWidget) =>
      reduced != oldWidget.reduced;
}

/// 리퀴드 글래스 표면.
///
/// 떠 있는 조작 막대와 버튼에만 씁니다. 뒤 화면을 굴절시키는 셰이더는 Impeller에서만
/// 돌아가고, 웹처럼 쓸 수 없는 곳에서는 흐림과 가장자리 빛으로 비슷하게 그립니다.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 999,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.shadow = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsets padding;

  /// 유리의 색. 비워 두면 테마에 맞춥니다.
  final Color? tint;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final content = Padding(padding: padding, child: child);
    return LayoutBuilder(builder: (context, constraints) {
      final radius = this.radius;
      final shape = _shapeOf(radius);
      final decoration = shadow
          ? ShapeDecoration(shape: shape, shadows: colors.glassShadow)
          : null;

      if (GlassPolicy.isReduced(context)) {
        return DecoratedBox(
          decoration: ShapeDecoration(
            shape: shape.copyWith(side: BorderSide(color: colors.line)),
            color: colors.raised,
            shadows: shadow ? colors.glassShadow : null,
          ),
          child: content,
        );
      }

      final program = AppShaders.glass;
      final lens =
          program != null && ui.ImageFilter.isShaderFilterSupported;
      final surface = lens
          ? _Lens(
              program: program,
              radius: radius,
              tint: tint ?? colors.glassTint,
              light: colors.glassLight,
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              child: content,
            )
          : ClipPath(
              clipper: ShapeBorderClipper(shape: shape),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                    sigmaX: 22, sigmaY: 22, tileMode: TileMode.mirror),
                child: CustomPaint(
                  painter: _FrostPainter(
                    radius: radius,
                    tint: tint ?? colors.frostTint,
                    light: colors.glassLight,
                  ),
                  child: content,
                ),
              ),
            );
      return decoration == null
          ? surface
          : DecoratedBox(decoration: decoration, child: surface);
    });
  }
}

RoundedSuperellipseBorder _shapeOf(double radius) =>
    RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius));

/// 셰이더를 쓸 수 없을 때의 유리. 옅은 색과 가장자리에 맺힌 빛으로 두께를 만듭니다.
class _FrostPainter extends CustomPainter {
  const _FrostPainter({
    required this.radius,
    required this.tint,
    required this.light,
  });

  final double radius;
  final Color tint;
  final double light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = radius.clamp(0.0, size.shortestSide / 2);
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    canvas.drawRRect(shape, Paint()..color = tint);
    Color white(double a) => Color.fromRGBO(255, 255, 255, a * light);
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          [white(.16), white(0), white(.05)],
          [0, .55, 1],
        ),
    );
    canvas.drawRRect(
      shape.deflate(.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [white(.75), white(.10), white(.08), white(.45)],
          [0, .38, .66, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_FrostPainter old) =>
      old.radius != radius || old.tint != tint || old.light != light;
}

/// 셰이더로 뒤 화면을 굴절시키는 유리.
class _Lens extends SingleChildRenderObjectWidget {
  const _Lens({
    required this.program,
    required this.radius,
    required this.tint,
    required this.light,
    required this.pixelRatio,
    required super.child,
  });

  final ui.FragmentProgram program;
  final double radius;
  final Color tint;
  final double light;
  final double pixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLens(
        shader: program.fragmentShader(),
        radius: radius,
        tint: tint,
        light: light,
        pixelRatio: pixelRatio,
      );

  @override
  void updateRenderObject(BuildContext context, _RenderLens render) {
    render
      ..radius = radius
      ..tint = tint
      ..light = light
      ..pixelRatio = pixelRatio;
  }
}

class _RenderLens extends RenderProxyBox {
  _RenderLens({
    required this._shader,
    required this._radius,
    required this._tint,
    required this._light,
    required this._pixelRatio,
  });

  final ui.FragmentShader _shader;

  double _radius;
  set radius(double value) {
    if (_radius == value) return;
    _radius = value;
    markNeedsPaint();
  }

  Color _tint;
  set tint(Color value) {
    if (_tint == value) return;
    _tint = value;
    markNeedsPaint();
  }

  double _light;
  set light(double value) {
    if (_light == value) return;
    _light = value;
    markNeedsPaint();
  }

  double _pixelRatio;
  set pixelRatio(double value) {
    if (_pixelRatio == value) return;
    _pixelRatio = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    // 셰이더는 화면 전체의 픽셀 좌표로 계산합니다.
    final scale = _pixelRatio;
    final origin = MatrixUtils.transformRect(
        getTransformTo(null), Offset.zero & size);
    final center = origin.center * scale;
    final half = Offset(origin.width / 2, origin.height / 2) * scale;
    final ratio = origin.width / size.width;
    final r = _radius.clamp(0.0, size.shortestSide / 2) * ratio * scale;
    final bevel = (size.shortestSide * .30).clamp(8.0, 20.0) * ratio * scale;
    var i = 2; // 0, 1은 엔진이 채우는 uSize입니다.
    for (final v in [
      center.dx, center.dy, half.dx, half.dy, r, //
      bevel, bevel * 1.15, scale * ratio, _light,
      _tint.r, _tint.g, _tint.b, _tint.a,
    ]) {
      _shader.setFloat(i++, v);
    }
    final filter = ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(_shader),
      inner: ui.ImageFilter.blur(
        sigmaX: 2.6,
        sigmaY: 2.6,
        tileMode: TileMode.mirror,
      ),
    );
    final shape = RSuperellipse.fromRectAndRadius(
        Offset.zero & size, Radius.circular(_radius.clamp(0.0, size.shortestSide / 2)));
    layer = context.pushClipRSuperellipse(
      needsCompositing,
      offset,
      Offset.zero & size,
      shape,
      (context, offset) {
        context.pushLayer(BackdropFilterLayer(filter: filter), super.paint, offset);
      },
      oldLayer: layer as ClipRSuperellipseLayer?,
    );
  }
}
