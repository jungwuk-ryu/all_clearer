import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/layout.dart';
import '../design/tokens.dart';
import '../widgets/buttons.dart';

/// 좌석 잡기 한 판의 규칙.
///
/// 빈자리는 다른 사람도 보고 있습니다. 앞쪽 자리일수록 빨리 사라지고, 고른 뒤에도
/// 확정하기 전까지는 빼앗길 수 있습니다. 그래서 가장 좋은 자리를 찾기보다 눈에 띈
/// 자리를 바로 확정하는 편이 유리합니다.
class SeatGame {
  SeatGame(math.Random random, {this.columns = 14, this.rows = 11}) {
    final open = 15 + random.nextInt(6);
    while (_life.length < open) {
      final seat = random.nextInt(columns * rows);
      if (isAisle(seat % columns)) continue;
      final front = 1 - (seat ~/ columns) / rows;
      // 지수분포: 평균 수명이 앞줄은 1.6초, 뒷줄은 4.4초.
      final mean = 4.4 - 2.8 * front;
      _life[seat] = ((.5 - mean * math.log(1 - random.nextDouble())) * 1e6)
          .round();
    }
  }

  final int columns;
  final int rows;
  final Map<int, int> _life = {};

  bool isAisle(int column) => column == 4 || column == 9;

  /// 처음부터 빈자리였는지.
  bool wasOpen(int seat) => _life.containsKey(seat);

  /// [atUs]에 아직 비어 있는지.
  bool isOpen(int seat, int atUs) => (_life[seat] ?? -1) > atUs;

  int openCount(int atUs) => _life.values.where((v) => v > atUs).length;

  String nameOf(int seat) {
    var column = seat % columns;
    for (var c = 0; c < seat % columns; c++) {
      if (isAisle(c)) column--;
    }
    return '${seat ~/ columns + 1}열 ${column + 1}번';
  }
}

class SeatPad extends StatefulWidget {
  const SeatPad({super.key, required this.onSecured, this.random});

  /// 확정까지 걸린 시간(µs)과 자리 이름.
  final void Function(int elapsedUs, String seat) onSecured;
  final math.Random? random;

  @override
  State<SeatPad> createState() => _SeatPadState();
}

class _SeatPadState extends State<SeatPad> {
  late final math.Random _random = widget.random ?? math.Random();
  late SeatGame _game = SeatGame(_random);

  /// 전체 시간과 이번 배치의 시간. 자리가 다 사라지면 배치만 새로 시작합니다.
  final _total = Stopwatch()..start();
  final _watch = Stopwatch()..start();
  late final Timer _timer =
      Timer.periodic(const Duration(milliseconds: 60), (_) => _tick());
  int? _selected;
  String _message = '빈자리를 고르고 바로 확정하세요';
  bool _bad = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _tick() {
    if (_done) return;
    if (_game.openCount(_watch.elapsedMicroseconds) == 0) {
      _game = SeatGame(_random);
      _watch.reset();
      _selected = null;
      _message = '취소된 자리가 다시 나왔어요';
      _bad = false;
    }
    setState(() {});
  }

  void _tap(int seat) {
    if (_game.isAisle(seat % _game.columns)) return;
    final open = _game.isOpen(seat, _watch.elapsedMicroseconds);
    setState(() {
      if (open) {
        HapticFeedback.selectionClick();
        _selected = seat;
        _bad = false;
        _message = '${_game.nameOf(seat)} 골랐어요. 확정하세요!';
      } else if (_game.wasOpen(seat)) {
        _bad = true;
        _message = '이미 팔린 자리예요';
      }
    });
  }

  void _confirm() {
    final seat = _selected;
    if (seat == null || _done) return;
    if (!_game.isOpen(seat, _watch.elapsedMicroseconds)) {
      HapticFeedback.heavyImpact();
      setState(() {
        _selected = null;
        _bad = true;
        _message = '한발 늦었어요. 다른 자리를 고르세요!';
      });
      return;
    }
    _done = true;
    HapticFeedback.mediumImpact();
    widget.onSecured(_total.elapsedMicroseconds, _game.nameOf(seat));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final layout = AppLayout.of(context);
    // 세워 두면 위쪽 면이 통째로 무대가 되므로 무대 표시를 빼고 자리를 키웁니다.
    final head = layout.isTabletop ? 0.0 : 40.0;
    return LayoutBuilder(builder: (context, box) {
      final wide = layout.isBook || box.maxWidth > box.maxHeight * 1.2;
      final fold = layout.isBook ? layout.fold : null;
      final controls = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              _message,
              textAlign: TextAlign.center,
              style: AppText.bodyStrong
                  .copyWith(color: _bad ? colors.danger : colors.textDim),
            ),
          ),
          const SizedBox(height: 14),
          AppButton('선택 완료',
              kind: ButtonKind.bright,
              onTap: _selected == null ? null : _confirm),
        ],
      );
      final map = LayoutBuilder(builder: (context, area) {
        final cell = math.min(area.maxWidth / _game.columns,
            (area.maxHeight - head) / _game.rows);
        final size = Size(cell * _game.columns, cell * _game.rows + head);
        return Center(
          child: GestureDetector(
            onTapDown: (d) {
              final x = d.localPosition.dx ~/ cell;
              final y = (d.localPosition.dy - head) ~/ cell;
              if (d.localPosition.dy < head ||
                  x < 0 ||
                  x >= _game.columns ||
                  y >= _game.rows) {
                return;
              }
              _tap(y * _game.columns + x);
            },
            child: CustomPaint(
              size: size,
              painter: _SeatPainter(
                game: _game,
                atUs: _watch.elapsedMicroseconds,
                selected: _selected,
                cell: cell,
                head: head,
              ),
            ),
          ),
        );
      });
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: wide
            ? Row(
                children: [
                  if (fold != null)
                    SizedBox(
                        width: fold.left -
                            MediaQuery.paddingOf(context).left -
                            32,
                        child: map)
                  else
                    Expanded(child: map),
                  SizedBox(width: fold == null ? 28 : fold.width + 24),
                  if (fold != null)
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: controls),
                      ),
                    )
                  else
                    SizedBox(width: 280, child: controls),
                ],
              )
            : Column(
                children: [
                  Expanded(child: map),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: controls),
                ],
              ),
      );
    });
  }
}

class _SeatPainter extends CustomPainter {
  const _SeatPainter({
    required this.game,
    required this.atUs,
    required this.selected,
    required this.cell,
    required this.head,
  });

  final SeatGame game;
  final int atUs;
  final int? selected;
  final double cell;

  /// 무대가 차지하는 높이. 0이면 그리지 않습니다.
  final double head;

  @override
  void paint(Canvas canvas, Size size) {
    if (head > 0) _stage(canvas, size);
    final gap = cell * .13;
    final taken = Paint()..color = const Color(0x1AFFFFFF);
    for (var seat = 0; seat < game.columns * game.rows; seat++) {
      final column = seat % game.columns;
      if (game.isAisle(column)) continue;
      final rect = Rect.fromLTWH(
          column * cell + gap,
          head + seat ~/ game.columns * cell + gap,
          cell - gap * 2,
          cell - gap * 2);
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(cell * .24));
      final open = game.isOpen(seat, atUs);
      if (seat == selected) {
        canvas
          ..drawRRect(shape.inflate(gap * 1.6),
              Paint()..color = const Color(0x66FFFFFF))
          ..drawRRect(shape, Paint()..color = const Color(0xFFFFFFFF));
      } else if (open) {
        canvas.drawRRect(
            shape,
            Paint()
              ..color = Color.lerp(Beam.colors[0], Beam.colors[2],
                  seat ~/ game.columns / game.rows)!);
      } else {
        canvas.drawRRect(shape, taken);
      }
    }
  }

  void _stage(Canvas canvas, Size size) {
    final stage = RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * .22, 0, size.width * .56, 26),
        const Radius.circular(9));
    canvas.drawRRect(stage, Paint()..color = const Color(0x1FFFFFFF));
    final label = TextPainter(
      text: TextSpan(
          text: 'STAGE',
          style: AppText.digits(11,
                  weight: 700, width: 120, color: const Color(0x99FFFFFF))
              .copyWith(letterSpacing: 2)),
      textDirection: TextDirection.ltr,
    )..layout();
    label
      ..paint(canvas,
          Offset((size.width - label.width) / 2, 13 - label.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_SeatPainter old) => true;
}

/// 세워 둔 화면의 위쪽 면에 놓는 무대. 좌석은 아래쪽 면에 깔립니다.
class StageSign extends StatelessWidget {
  const StageSign({super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 26),
          child: ExcludeSemantics(
            child: Text(
              'STAGE',
              textScaler: TextScaler.noScaling,
              style: AppText.digits(58,
                      weight: 800, width: 130, color: const Color(0xE6FFFFFF))
                  .copyWith(letterSpacing: 5),
            ),
          ),
        ),
      );
}
