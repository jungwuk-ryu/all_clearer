import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'ramp.dart';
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
        ..shader = Ramp.linear(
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
        ..shader = Ramp.linear(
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
    required super.child,
  });

  final ui.FragmentProgram program;
  final double radius;
  final Color tint;
  final double light;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLens(
        shader: program.fragmentShader(),
        radius: radius,
        tint: tint,
        light: light,
      );

  @override
  void updateRenderObject(BuildContext context, _RenderLens render) {
    render
      ..radius = radius
      ..tint = tint
      ..light = light;
  }
}

class _RenderLens extends RenderProxyBox {
  _RenderLens({
    required this._shader,
    required this._radius,
    required this._tint,
    required this._light,
  });

  final ui.FragmentShader _shader;
  final _lens = LayerHandle<_LensLayer>();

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

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void dispose() {
    _lens.layer = null;
    _shader.dispose();
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    final bounds = Offset.zero & size;
    final radius = _radius.clamp(0.0, size.shortestSide / 2);
    layer = context.pushClipRSuperellipse(
      needsCompositing,
      offset,
      bounds,
      RSuperellipse.fromRectAndRadius(bounds, Radius.circular(radius)),
      (context, offset) {
        final lens = _lens.layer ??= _LensLayer(_shader);
        lens
          ..rect = offset & size
          ..radius = radius
          ..tint = _tint
          ..light = _light;
        context.pushLayer(lens, super.paint, offset);
      },
      oldLayer: layer as ClipRSuperellipseLayer?,
    );
  }
}

/// 화면을 합치는 순간에 렌즈의 자리를 정하는 레이어.
///
/// 셰이더는 화면 전체의 픽셀 좌표로 계산하므로 유리가 화면 어디에 있는지 알아야
/// 합니다. 그리는 순간에 정해 두면 화면 전환처럼 레이어만 움직일 때 자리가 어긋나기
/// 때문에, 매 프레임 합칠 때마다 다시 셉니다.
class _LensLayer extends ContainerLayer {
  _LensLayer(this._shader);

  final ui.FragmentShader _shader;

  /// 부모 레이어에서 본 유리의 자리.
  Rect rect = Rect.zero;
  double radius = 0;
  Color tint = const Color(0x00000000);
  double light = 0;

  ui.ImageFilter? _filter;
  List<double> _aimed = const [];

  @override
  bool get alwaysNeedsAddToScene => true;

  Matrix4 _toScreen() {
    final chain = <ContainerLayer>[];
    for (ContainerLayer? a = parent; a != null; a = a.parent) {
      chain.add(a);
    }
    final transform = Matrix4.identity();
    for (var i = chain.length - 1; i > 0; i--) {
      chain[i].applyTransform(chain[i - 1], transform);
    }
    if (chain.isNotEmpty) chain.first.applyTransform(this, transform);
    return transform;
  }

  ui.ImageFilter _aim() {
    final box = MatrixUtils.transformRect(_toScreen(), rect);
    final scale = box.width / rect.width;
    final bevel = (rect.shortestSide * .30).clamp(8.0, 20.0) * scale;
    final values = [
      box.center.dx, box.center.dy, box.width / 2, box.height / 2, //
      radius * scale, bevel, bevel * 1.15, scale, light,
      tint.r, tint.g, tint.b, tint.a,
    ];
    final ready = _filter;
    if (ready != null && listEquals(values, _aimed)) return ready;
    _aimed = values;
    // 0번과 1번은 엔진이 채우는 uSize입니다.
    for (final (i, v) in values.indexed) {
      _shader.setFloat(i + 2, v);
    }
    return _filter = ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(_shader),
      inner: ui.ImageFilter.blur(
        sigmaX: 2.6,
        sigmaY: 2.6,
        tileMode: TileMode.mirror,
      ),
    );
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    engineLayer = builder.pushBackdropFilter(
      _aim(),
      oldLayer: engineLayer as ui.BackdropFilterEngineLayer?,
    );
    addChildrenToScene(builder);
    builder.pop();
  }
}
