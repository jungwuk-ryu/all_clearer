import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../design/shaders.dart';
import '../design/tokens.dart';

/// 지평선의 상태. 값이 바뀌면 그림만 다시 그립니다.
class HorizonState extends ChangeNotifier {
  HorizonState({this._energy = 0, this._flood = 0});

  double _energy;

  /// 오픈이 가까울수록 1에 다가갑니다.
  double get energy => _energy;

  double _flood;

  /// 열린 뒤 빛이 차오른 정도.
  double get flood => _flood;

  void set({required double energy, double flood = 0}) {
    if (energy == _energy && flood == _flood) return;
    _energy = energy;
    _flood = flood;
    notifyListeners();
  }
}

/// 오픈을 기다리는 지평선 배경.
class Horizon extends StatefulWidget {
  const Horizon({
    super.key,
    required this.state,
    this.line = .72,
    this.animate = true,
    this.ink = Beam.ink,
    this.child,
  });

  final HorizonState state;

  /// 선의 높이(0 위 ~ 1 아래).
  final double line;
  final bool animate;
  final Color ink;
  final Widget? child;

  @override
  State<Horizon> createState() => _HorizonState();
}

class _HorizonState extends State<Horizon> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((elapsed) {
    // 아주 느린 움직임이라 초당 30번이면 충분합니다.
    final t = (elapsed.inMilliseconds ~/ 33) * .033;
    if (t != _time.value) _time.value = t;
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Horizon oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.animate && !MediaQuery.disableAnimationsOf(context);
    if (run && !_ticker.isActive) {
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _HorizonPainter(
            state: widget.state,
            time: _time,
            line: widget.line,
            ink: widget.ink,
          ),
          isComplex: true,
          child: widget.child,
        ),
      );
}

class _HorizonPainter extends CustomPainter {
  _HorizonPainter({
    required this.state,
    required this.time,
    required this.line,
    required this.ink,
  })  : _shader = AppShaders.horizon?.fragmentShader(),
        super(repaint: Listenable.merge([state, time]));

  final HorizonState state;
  final ValueNotifier<double> time;
  final double line;
  final Color ink;
  final ui.FragmentShader? _shader;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final shader = _shader;
    if (shader == null) {
      // 셰이더가 없으면 그러데이션으로 대신합니다.
      canvas.drawRect(rect, Paint()..color = ink);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              ink,
              Color.lerp(ink, Beam.colors[1], .2 + state.energy * .5)!,
              ink,
            ],
            stops: [0, line, 1],
          ).createShader(rect),
      );
      return;
    }
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time.value)
      ..setFloat(3, line)
      ..setFloat(4, state.energy)
      ..setFloat(5, state.flood)
      ..setFloat(6, ink.r)
      ..setFloat(7, ink.g)
      ..setFloat(8, ink.b);
    canvas.drawRect(rect, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_HorizonPainter old) =>
      old.line != line || old.ink != ink || old.state != state;
}
