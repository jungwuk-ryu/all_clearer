import 'package:flutter/widgets.dart';

import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../routes.dart';
import 'captcha.dart';
import 'drill_scaffold.dart';
import 'seat_map.dart';

/// 보안문자와 좌석 잡기. 둘 다 "여러 판을 하고 평균 시간을 잰다"는 구조가 같습니다.
class QuickDrillScreen extends StatefulWidget {
  const QuickDrillScreen({super.key, required this.drill})
      : assert(drill == Drill.captcha || drill == Drill.seat);

  final Drill drill;

  static Future<void> open(BuildContext context, Drill drill) =>
      Navigator.of(context, rootNavigator: true).push(
          SceneRoute<void>(builder: (_) => QuickDrillScreen(drill: drill)));

  @override
  State<QuickDrillScreen> createState() => _QuickDrillScreenState();
}

class _QuickDrillScreenState extends State<QuickDrillScreen> {
  bool _started = false;
  final List<int> _times = [];

  bool get _captcha => widget.drill == Drill.captcha;
  int get _rounds => _captcha ? 5 : 3;
  bool get _finished => _times.length == _rounds;
  int get _average => _times.reduce((a, b) => a + b) ~/ _times.length;

  void _start() => setState(() {
        _started = true;
        _times.clear();
      });

  void _solved(int us) {
    setState(() => _times.add(us));
    if (!_finished) return;
    AppScope.of(context).store.addDrill(DrillRecord(
          drill: widget.drill,
          atUs: DateTime.now().microsecondsSinceEpoch,
          valueUs: _average,
        ));
  }

  @override
  Widget build(BuildContext context) => DrillScaffold(
        title: widget.drill.label,
        steps: _started && !_finished ? _rounds : 0,
        step: _times.length,
        line: !_started
            ? DrillIntro.geometryOf(context).line
            : _finished
                ? DrillResult.geometryOf(context).line
                : null,
        page: !_started
            ? _intro()
            : _finished
                ? _result()
                : null,
        hands: !_captcha,
        sky: const StageSign(),
        child: _started && !_finished
            ? KeyedSubtree(
                key: ValueKey(_times.length),
                child: _captcha ? _captchaRound() : _seatRound(),
              )
            : null,
      );

  Widget _intro() => _captcha
      ? DrillIntro(
          lift: 34,
          art: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: const SizedBox(
              width: 280,
              height: 104,
              child: CustomPaint(
                  painter: CaptchaPainter(text: 'KLEARS', seed: 5)),
            ),
          ),
          headline: '보안문자를\n빠르고 정확하게',
          detail: '틀리면 처음부터예요. 서두르기보다 한 번에 맞히는 편이 빨라요. '
              '다섯 문제를 풀어요.',
          onStart: _start,
        )
      : DrillIntro(
          lift: 8,
          art: Icon(AppIcons.seatFill, size: 104, color: Beam.colors[0]),
          headline: '망설이는 사이에\n자리가 사라져요',
          detail: '가장 좋은 자리보다 눈에 띈 자리를 바로 확정하세요. '
              '고른 뒤에도 확정 전까지는 빼앗길 수 있어요. 세 판을 해요.',
          onStart: _start,
        );

  Widget _captchaRound() {
    final low = CaptchaPad.isLow(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, low ? 6 : 24, 20, low ? 6 : 24),
      child: Center(
        child: Column(
          children: [
            if (!low) ...[
              ElapsedText(
                style: AppText.digits(34,
                    weight: 640, width: 100, color: AppColors.dark.text),
              ),
              const SizedBox(height: 16),
            ],
            CaptchaPad(onSolved: _solved),
          ],
        ),
      ),
    );
  }

  Widget _seatRound() => SeatPad(onSecured: (us, _) => _solved(us));

  Widget _result() {
    final seconds = _average / 1e6;
    final previous = [
      for (final r in AppScope.of(context).store.drills)
        if (r.drill == widget.drill) r.valueUs,
    ];
    final best = previous.isEmpty ||
        previous.every((v) => v >= _average);
    return DrillResult(
      caption: _captcha ? '한 문제에 걸린 시간' : '한 자리를 잡는 데 걸린 시간',
      value: '${seconds.toStringAsFixed(1)}초',
      headline: best && previous.length > 1 ? '가장 빠른 기록이에요!' : _praise(seconds),
      detail: '가장 빨랐던 판은 ${durationText(_times.reduce((a, b) => a < b ? a : b))}'
          '였어요.',
      onAgain: _start,
    );
  }

  String _praise(double seconds) {
    final fast = _captcha ? 3.2 : 1.8;
    final good = _captcha ? 5.0 : 3.0;
    if (seconds <= fast) return '실전에서도 이대로만 하세요';
    if (seconds <= good) return '좋은 속도예요';
    return '몇 번 더 하면 손에 익어요';
  }
}
