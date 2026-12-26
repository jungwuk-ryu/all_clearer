import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/time/time_source.dart';
import '../../core/timing/golden_timing.dart';
import '../../core/timing/opening.dart';
import '../../data/ticket.dart';
import '../../live/live_session.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../live/live_horizon.dart';
import '../routes.dart';
import '../widgets/controls.dart';
import '../widgets/digits.dart';
import '../widgets/frame_clock.dart';
import '../widgets/stage.dart';
import '../widgets/surfaces.dart';
import 'captcha.dart';
import 'drill_scaffold.dart';
import 'seat_map.dart';
import '../widgets/prose.dart';

/// 카운트다운부터 좌석까지 한 번에 겪어 보는 연습.
class RehearsalScreen extends StatefulWidget {
  const RehearsalScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true)
          .push(SceneRoute<void>(builder: (_) => const RehearsalScreen()));

  @override
  State<RehearsalScreen> createState() => _RehearsalScreenState();
}

enum _Part { intro, count, queue, captcha, seat, done }

class _RehearsalScreenState extends State<RehearsalScreen>
    with TickerProviderStateMixin, FrameClockMixin {
  late final AppServices _services = AppScope.of(context);
  _Part _part = _Part.intro;
  LiveSession? _session;
  LiveHorizon? _horizon;
  late QueueSimulation _queue;
  Timer? _timer;

  /// 단계마다 걸린 시간(µs).
  final Map<_Part, int> _times = {};
  int _early = 0;
  String _seat = '';

  /// 보안문자를 끼워 넣을지. 예매처가 공연마다 따로 켜는 단계라 기본은 끕니다. 보안문자가
  /// 나오는 티켓을 쥐고 있으면 켜 둡니다.
  late bool _captcha = _services.store.settings.rehearseCaptcha ||
      _services.store.tickets.any((t) => t.captcha);

  /// 누른 다음에 지나는 단계들.
  List<_Part> get _path =>
      [_Part.queue, if (_captcha) _Part.captcha, _Part.seat];

  /// 오픈한 순간의 단조 시각.
  int _openAt = 0;
  int _partAt = 0;

  int get _total => _times.values.fold(0, (a, b) => a + b);

  @override
  get frameSource => _services.clock;

  @override
  void dispose() {
    _timer?.cancel();
    _horizon?.dispose();
    _session?.dispose();
    super.dispose();
  }

  void _setCaptcha(bool on) {
    setState(() => _captcha = on);
    final store = _services.store;
    store.settings = store.settings.copyWith(rehearseCaptcha: on);
  }

  void _start() {
    _times.clear();
    _early = 0;
    final session = LiveSession(
      _services,
      const Ticket(
        id: 'rehearsal',
        title: '실전 리허설',
        source: StandardSource(),
        opening: RepeatOpening.onTheHour,
        style: OpenStyle.strict,
      ),
      rehearsal: true,
    )..start();
    setState(() {
      _session = session;
      _horizon = LiveHorizon(session, frame);
      _part = _Part.count;
    });
  }

  /// 예매하기를 눌렀습니다. 네트워크를 지나는 시간까지 더해 도착 시각을 셉니다.
  void _press(int upUs) {
    final session = _session!;
    final delay = upUs + 15000 - session.openAtUs;
    if (delay < 0) {
      HapticFeedback.heavyImpact();
      setState(() => _early++);
      return;
    }
    HapticFeedback.mediumImpact();
    _openAt = session.openAtUs;
    _times[_Part.count] = delay;
    _queue = QueueSimulation(delayUs: delay, random: math.Random());
    _partAt = _openAt + delay;
    final horizon = _horizon;
    _session = null;
    _horizon = null;
    setState(() => _part = _Part.queue);
    // 사라지는 화면이 마지막까지 쓰므로 전환이 끝난 뒤 정리합니다.
    Timer(Motion.slow, () {
      horizon?.dispose();
      session.dispose();
    });
    _timer = Timer(Duration(microseconds: _queue.waitUs), () {
      if (mounted) _next(_Part.queue);
    });
  }

  void _next(_Part finished) {
    final now = _services.clock.nowUs();
    _times[finished] = now - _partAt;
    _partAt = now;
    final left = _path.skipWhile((p) => p != finished).skip(1);
    setState(() => _part = left.firstOrNull ?? _Part.done);
    if (_part != _Part.done) return;
    _services.store.addDrill(DrillRecord(
      drill: Drill.rehearsal,
      atUs: DateTime.now().microsecondsSinceEpoch,
      valueUs: _total,
    ));
  }

  @override
  Widget build(BuildContext context) => DrillScaffold(
        title: switch (_part) {
          _Part.queue => '대기열',
          _Part.captcha => '보안문자',
          _Part.seat => '좌석 선택',
          _ => '실전 리허설',
        },
        horizon: _horizon,
        line: switch (_part) {
          _Part.intro => DrillIntro.geometryOf(context, option: true).line,
          _Part.count => _CountPage.geometryOf(context).line,
          _Part.done => DrillResult.geometryOf(context).line,
          _ => null,
        },
        page: switch (_part) {
          _Part.intro => DrillIntro(
              lift: 40,
              art: _PathArt(captcha: _captcha),
              headline: '처음부터 끝까지\n한 번에',
              detail: '오픈한 순간부터 자리를 확정할 때까지\n몇 초가 걸리는지 재 드려요.',
              option: RowGroup(
                children: [
                  ListRow(
                    title: '보안문자 넣기',
                    subtitle: '‘안심예매’나 ‘자동예매방지’가 적힌 공연이라면',
                    trailing: AppSwitch(
                      label: '보안문자 넣기',
                      value: _captcha,
                      onChanged: _setCaptcha,
                    ),
                  ),
                ],
              ),
              startLabel: '13초 뒤 오픈',
              onStart: _start,
            ),
          _Part.count => _CountPage(
              session: _session!,
              frame: frame,
              early: _early,
              onPress: _press,
            ),
          _Part.done => _result(),
          _ => null,
        },
        hands: _part == _Part.seat,
        sky: const StageSign(),
        child: switch (_part) {
          _Part.queue => _QueueView(queue: _queue),
          _Part.captcha =>
            CaptchaRound(onSolved: (_) => _next(_Part.captcha)),
          _Part.seat => SeatPad(onSecured: (_, seat) {
              _seat = seat;
              _next(_Part.seat);
            }),
          _ => null,
        },
      );

  Widget _result() {
    final slowest = _path.reduce((a, b) => _times[a]! >= _times[b]! ? a : b);
    return DrillResult(
      caption: '오픈부터 $_seat 확정까지',
      value: '${(_total / 1e6).toStringAsFixed(1)}초',
      headline: '모의 대기 순번 ${thousands(_queue.rank)}번',
      detail: switch (slowest) {
        _Part.queue => '대기열에서 가장 오래 걸렸어요.\n누르는 순간이 빠를수록 크게 줄어요.',
        _Part.captcha => '보안문자에서 가장 오래 걸렸어요.\n따로 연습하면 금방 줄어요.',
        _ => '좌석에서 가장 오래 걸렸어요.\n눈에 띈 자리를 바로 확정해 보세요.',
      },
      extra: _Breakdown(
        parts: [
          for (final (i, part) in [_Part.count, ..._path].indexed)
            (
              switch (part) {
                _Part.count => '누르기',
                _Part.queue => '대기열',
                _Part.captcha => '보안문자',
                _ => '좌석',
              },
              _times[part]!,
              Beam.colors[i],
            ),
        ],
      ),
      onAgain: _start,
    );
  }
}

/// 늦게 누를수록 뒤로 밀리는 대기열을 흉내 냅니다.
///
/// 사람들이 몰리는 모양을 와이블 분포로 두었습니다. 실제 예매처의 순번이 아니라
/// 0.1초의 차이가 얼마나 큰지 느껴 보기 위한 모형입니다.
class QueueSimulation {
  QueueSimulation({required int delayUs, required math.Random random})
      : rank = _rank(delayUs, random);

  static const _crowd = 42000;
  static const _perSecond = 3000;

  final int rank;

  int get waitUs => ((rank / _perSecond).clamp(.9, 7.5) * 1e6).round();

  static int _rank(int delayUs, math.Random random) {
    final seconds = delayUs / 1e6;
    final share = 1 - math.exp(-math.pow(seconds / 1.4, 1.35));
    return 1 + (_crowd * share * (.92 + .16 * random.nextDouble())).round();
  }
}

String thousands(int n) => '$n'.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// 카운트다운과 예매하기 버튼.
class _CountPage extends StatefulWidget {
  const _CountPage({
    required this.session,
    required this.frame,
    required this.early,
    required this.onPress,
  });

  final LiveSession session;
  final FrameClock frame;

  /// 너무 일찍 누른 횟수.
  final int early;
  final ValueChanged<int> onPress;

  static DrillGeometry geometryOf(BuildContext context) =>
      DrillGeometry.of(context, .60);

  @override
  State<_CountPage> createState() => _CountPageState();
}

class _CountPageState extends State<_CountPage> {
  final _digits = DigitCanvas();
  Timer? _blocked;
  bool _down = false;

  @override
  void didUpdateWidget(_CountPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.early > oldWidget.early) {
      _blocked?.cancel();
      _blocked = Timer(const Duration(milliseconds: 1100), () {
        if (mounted) setState(() => _blocked = null);
      });
    }
  }

  @override
  void dispose() {
    _blocked?.cancel();
    _digits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = _CountPage.geometryOf(context);
    final bounce = math.min(110.0, g.size.height * .13);
    return Stack(
      children: [
        if (g.beside) DrillShade(geometry: g),
        Positioned.fill(
          child: CustomPaint(
            painter: StagePainter(
              frame: widget.frame,
              countdown: widget.session,
              canvasDigits: _digits,
              flash: widget.session.services.store.settings.flash,
              maxDigits: math.min(g.scene.width * .62, 360),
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
            alignment: g.beside ? Alignment.center : Alignment.bottomCenter,
            child: _controls(),
          ),
        ),
      ],
    );
  }

  Widget _controls() {
    const colors = AppColors.dark;
    final session = widget.session;
    final blocked = _blocked != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: Motion.quick,
          child: Text(
            blocked ? '아직 오픈 전이에요!' : '일찍 누르면 1초 동안 막혀요',
            key: ValueKey(blocked),
            style: AppText.bodyStrong
                .copyWith(color: blocked ? colors.danger : colors.textDim),
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          button: true,
          label: '예매하기',
          excludeSemantics: true,
          onTap: () => widget.onPress(session.services.clock.nowUs()),
          child: Listener(
            onPointerDown: (_) => setState(() => _down = true),
            onPointerCancel: (_) => setState(() => _down = false),
            onPointerUp: (e) {
              setState(() => _down = false);
              if (blocked) return;
              widget.onPress(session.services.pointers.read(e.timeStamp));
            },
            child: AnimatedScale(
              duration: const Duration(milliseconds: 70),
              scale: _down ? .97 : 1,
              child: AnimatedContainer(
                duration: Motion.quick,
                height: 68,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: blocked
                      ? const Color(0x40FFFFFF)
                      : const Color(0xFFFFFFFF),
                ),
                child: Text('예매하기',
                    style: AppText.title.copyWith(color: Beam.ink)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _QueueView extends StatefulWidget {
  const _QueueView({required this.queue});

  final QueueSimulation queue;

  @override
  State<_QueueView> createState() => _QueueViewState();
}

class _QueueViewState extends State<_QueueView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: Duration(microseconds: widget.queue.waitUs),
  )..forward();

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AnimatedBuilder(
            animation: _progress,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('내 앞에 남은 사람',
                    style: AppText.label.copyWith(color: colors.textDim)),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(
                    thousands((widget.queue.rank * (1 - _progress.value))
                        .round()),
                    style: AppText.digits(72,
                        weight: 760, width: 108, color: colors.text),
                  ),
                ),
                const SizedBox(height: 22),
                Container(
                  height: 8,
                  decoration: const ShapeDecoration(
                      shape: StadiumBorder(), color: Color(0x1FFFFFFF)),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: math.max(.03, _progress.value),
                    child: const DecoratedBox(
                      decoration: ShapeDecoration(
                          shape: StadiumBorder(), gradient: Beam.horizontal),
                      child: SizedBox.expand(),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Prose('새로고침하면 맨 뒤로 가요. 그대로 기다리세요.',
                    style: AppText.caption.copyWith(color: colors.textDim)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 단계마다 걸린 시간을 한 줄로.
class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.parts});

  final List<(String, int, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 12,
            child: Row(
              spacing: 2,
              children: [
                for (final (_, us, color) in parts)
                  Expanded(
                    // 아주 짧은 단계도 보이도록 최소 폭을 둡니다.
                    flex: math.max(us ~/ 1000, 120),
                    child: ColoredBox(
                        color: color, child: const SizedBox.expand()),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final (name, us, color) in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text('$name ${(us / 1e6).toStringAsFixed(us < 1000000 ? 2 : 1)}초',
                      style: AppText.caption.copyWith(color: colors.textDim)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// 지나갈 단계들. 보안문자를 켜면 대기열과 좌석 사이가 벌어지며 끼어듭니다.
class _PathArt extends StatelessWidget {
  const _PathArt({required this.captcha});

  final bool captcha;

  static Widget _step(IconData icon, Color color) => Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: .22),
        ),
        child: Icon(icon, size: 25, color: color),
      );

  @override
  Widget build(BuildContext context) {
    const link =
        SizedBox(width: 18, height: 2, child: ColoredBox(color: Color(0x33FFFFFF)));
    return TweenAnimationBuilder<double>(
      tween: Tween(end: captcha ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : Motion.normal,
      curve: Motion.ease,
      builder: (context, open, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _step(AppIcons.countdown, Beam.colors[0]),
          link,
          _step(AppIcons.queue, Beam.colors[1]),
          link,
          if (open > 0)
            ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: open,
                child: Opacity(
                  opacity: open,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [_step(AppIcons.puzzle, Beam.colors[2]), link],
                  ),
                ),
              ),
            ),
          _step(AppIcons.seat,
              Color.lerp(Beam.colors[2], Beam.colors[3], open)!),
        ],
      ),
    );
  }
}
