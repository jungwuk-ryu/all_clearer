import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../core/cue/cue_plan.dart';
import '../../core/timing/tap_profile.dart';
import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../routes.dart';
import '../widgets/digits.dart';
import '../widgets/frame_clock.dart';
import '../widgets/horizon.dart';
import '../widgets/stage.dart';
import 'beat_drill.dart';
import 'drill_scaffold.dart';

/// 박자에 맞춰 누르는 연습이자, 손끝의 버릇을 재는 곳.
class TimingScreen extends StatefulWidget {
  const TimingScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true)
          .push(SceneRoute<void>(builder: (_) => const TimingScreen()));

  @override
  State<TimingScreen> createState() => _TimingScreenState();
}

enum _Step { intro, running, done }

class _TimingScreenState extends State<TimingScreen>
    with TickerProviderStateMixin, FrameClockMixin {
  late final AppServices _services = AppScope.of(context);
  late final BeatDrill _drill = BeatDrill(_services)..addListener(_changed);
  final _digits = DigitCanvas();
  final _horizon = HorizonState(energy: .42);
  _Step _step = _Step.intro;
  TapProfile? _result;
  List<TapSample> _taps = const [];

  @override
  get frameSource => _services.clock;

  @override
  void initState() {
    super.initState();
    frame.addListener(_glow);
  }

  void _glow() {
    if (_step != _Step.running) return;
    final since = -_drill.beatLeftUs(frame.nowUs);
    final pulse = since > -2100000 && since < 600000 ? beatPulse(since) : 0.0;
    _horizon.set(energy: ((.42 + .4 * pulse) * 200).round() / 200);
  }

  void _changed() {
    if (_drill.isRunning) return setState(() {});
    if (_step != _Step.running) return;
    final now = DateTime.now().microsecondsSinceEpoch;
    final profile = TapProfile.fromTaps(_drill.taps, atUs: now);
    _horizon.set(energy: .42);
    setState(() {
      _step = _Step.done;
      _taps = _drill.taps;
      _result = profile;
    });
    if (profile == null) return;
    _services.store
      ..addTaps(profile)
      ..addDrill(DrillRecord(
          drill: Drill.timing, atUs: now, valueUs: profile.sigmaUs));
  }

  void _start() {
    setState(() => _step = _Step.running);
    _drill.start();
  }

  @override
  void dispose() {
    _drill
      ..removeListener(_changed)
      ..dispose();
    _digits.dispose();
    _horizon.dispose();
    super.dispose();
  }

  static DrillGeometry _stageOf(BuildContext context) =>
      DrillGeometry.of(context, .62, panel: false);

  @override
  Widget build(BuildContext context) => DrillScaffold(
        title: '손끝 맞추기',
        steps: _step == _Step.running ? _drill.rounds : 0,
        step: _drill.round,
        horizon: _horizon,
        line: switch (_step) {
          _Step.intro => DrillIntro.geometryOf(context),
          _Step.running => _stageOf(context),
          _Step.done => DrillResult.geometryOf(context),
        }
            .line,
        page: switch (_step) {
          _Step.intro => DrillIntro(
              art: const BouncingSun(line: false),
              headline: '세 번째 박에\n한 번 누르세요',
              detail: '해가 선에 닿는 박자를 따라 “둘, 하나, 지금!”. 여덟 번이면 '
                  '내 손끝의 버릇을 알 수 있어요.',
              onStart: _start,
            ),
          _Step.running => _stage(),
          _Step.done => _done(),
        },
      );

  Widget _stage() {
    final g = _stageOf(context);
    final bounce = math.min(110.0, g.size.height * .13);
    return Listener(
      key: const ValueKey('stage'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: _drill.pointerDown,
      onPointerUp: _drill.pointerUp,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              foregroundPainter: _DotsPainter(
                taps: _drill.taps,
                center: g.scene.center.dx,
                lineY: g.lineY,
                repaint: _drill,
              ),
              painter: StagePainter(
                frame: frame,
                countdown: _drill,
                canvasDigits: _digits,
                flash: false,
                maxDigits: math.min(g.size.width * .6, 340),
                geometry: StageGeometry(
                  digits: Rect.fromLTRB(g.scene.left, g.scene.top,
                      g.scene.right, g.lineY - bounce - 34),
                  lineY: g.lineY,
                  sunX: g.scene.center.dx,
                  sunRadius: 10,
                  bounce: bounce,
                ),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: g.words,
            child: Align(
              alignment:
                  g.beside ? Alignment.center : Alignment.bottomCenter,
              child: Text('화면 어디든 한 번 톡 누르세요',
                  style: AppText.body.copyWith(color: AppColors.dark.textDim)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _done() {
    final result = _result;
    if (result == null) {
      return DrillResult(
        caption: '잰 횟수',
        value: '${_taps.length}/${_drill.rounds}',
        headline: '조금만 더 눌러 주세요',
        detail: '박자에 맞춰 누른 기록이 여섯 번은 있어야 버릇을 알 수 있어요.',
        onAgain: _start,
      );
    }
    final sigma = result.sigmaUs / 1000;
    final up = result.upBiasUs;
    return DrillResult(
      caption: '손끝의 흔들림',
      value: '±${sigma.round()}ms',
      headline: sigma <= 15
          ? '기계처럼 정확해요'
          : sigma <= 25
              ? '아주 고르게 눌러요'
              : sigma <= 40
                  ? '안정적이에요'
                  : '몇 번 더 하면 고르게 돼요',
      detail: '버튼은 손을 뗄 때 눌려요. 지금은 신호보다 평균 '
          '${durationText(up)} ${up < 0 ? '먼저' : '뒤에'} 떼네요. '
          '실전에서는 신호를 그만큼 옮겨 드릴게요.',
      onLine: CustomPaint(
        painter: SpreadPainter(
            values: [for (final t in _taps) t.upUs], center: up),
      ),
      onAgain: _start,
    );
  }
}

/// 누른 자리를 선 아래에 점으로 남깁니다. 숫자로 평가하지 않습니다. 점수를 의식하면
/// 평소와 다르게 누르게 되고, 그러면 버릇을 잴 수 없습니다.
class _DotsPainter extends CustomPainter {
  _DotsPainter({
    required this.taps,
    required this.center,
    required this.lineY,
    super.repaint,
  });

  final List<TapSample> taps;
  final double center;
  final double lineY;

  @override
  void paint(Canvas canvas, Size size) {
    final reach = math.min(size.width * .42, 240.0);
    final y = lineY + 40;
    canvas.drawLine(
      Offset(center, y - 9),
      Offset(center, y + 9),
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
    for (final (i, tap) in taps.indexed) {
      final x = center + (tap.downUs / 200000).clamp(-1.0, 1.0) * reach;
      final fresh = i == taps.length - 1;
      canvas.drawCircle(
        Offset(x, y),
        fresh ? 6 : 4,
        Paint()
          ..color = fresh ? Beam.colors[0] : const Color(0x80FFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.taps.length != taps.length || old.lineY != lineY;
}

/// 누른 순간들이 평균에서 얼마나 흩어졌는지. 지평선 위에 점으로 찍습니다.
class SpreadPainter extends CustomPainter {
  const SpreadPainter({required this.values, required this.center});

  final List<int> values;
  final int center;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    const range = 120000;
    double x(int us) =>
        size.width / 2 +
        ((us - center) / range).clamp(-1.0, 1.0) * size.width * .48;
    for (final v in values) {
      canvas.drawCircle(
          Offset(x(v), y),
          9,
          Paint()
            ..color = Beam.colors[0].withValues(alpha: .34)
            ..blendMode = BlendMode.plus);
      canvas.drawCircle(
          Offset(x(v), y), 3, Paint()..color = const Color(0xFFFFFFFF));
    }
    canvas.drawLine(
        Offset(size.width / 2, y - 16),
        Offset(size.width / 2, y + 16),
        Paint()
          ..color = const Color(0xB3FFFFFF)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(SpreadPainter old) =>
      old.values != values || old.center != center;
}

/// 설명 화면에서 조용히 튀는 해.
class BouncingSun extends StatefulWidget {
  const BouncingSun({
    super.key,
    this.width = 220,
    this.height = 120,
    this.line = true,
  });

  final double width;
  final double height;

  /// 선을 직접 그릴지. 뒤에 지평선이 있으면 끄고 아래 변을 선에 맞춥니다.
  final bool line;

  @override
  State<BouncingSun> createState() => _BouncingSunState();
}

class _BouncingSunState extends State<BouncingSun>
    with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<int>(0);
  late final Ticker _ticker =
      createTicker((e) => _time.value = e.inMicroseconds);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(widget.width, widget.height),
        painter: _SunLoopPainter(_time, line: widget.line),
      );
}

class _SunLoopPainter extends CustomPainter {
  _SunLoopPainter(this.time, {required this.line}) : super(repaint: time);

  final ValueNotifier<int> time;
  final bool line;

  @override
  void paint(Canvas canvas, Size size) {
    final y = line ? size.height - 14 : size.height;
    final t = (time.value % 1000000) / 1e6;
    final h = 4 * t * (1 - t) * (y - 30);
    final glow = math.exp(-t / .16);
    final rail = Rect.fromLTWH(0, y - 1, size.width, 2);
    canvas.drawRect(
        rail,
        Paint()
          ..shader = LinearGradient(colors: [
            for (final (i, c) in Beam.colors.indexed)
              Color.lerp(c, const Color(0xFFFFFFFF), .3 + .5 * glow)!
                  .withValues(
                      alpha: i == 0 || i == 3
                          ? 0
                          : (line ? .6 : 0) + .4 * glow),
          ]).createShader(rail));
    final center = Offset(size.width / 2, y - 10 - h);
    canvas
      ..drawCircle(
          center,
          34,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = const RadialGradient(
                    colors: [Color(0x66BBD0FF), Color(0x004F6BF0)])
                .createShader(Rect.fromCircle(center: center, radius: 34)))
      ..drawCircle(center, 9, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(_SunLoopPainter old) => false;
}
