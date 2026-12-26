import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/layout.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../page_frame.dart';
import '../widgets/pressable.dart';
import '../widgets/prose.dart';
import '../widgets/surfaces.dart';
import 'captcha.dart';
import 'quick_drills.dart';
import 'rehearsal_screen.dart';
import 'timing_screen.dart';

/// 연습 탭.
class PracticeView extends StatelessWidget {
  const PracticeView({super.key});

  static const _gap = 12.0;

  /// 카드를 빼고 제목과 여백이 차지하는 높이.
  static const _frame = 132.0;

  /// 그림을 키우지 않았을 때 넓은 화면에 놓인 카드들의 높이.
  static const _plain = 382.0;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final store = services.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        List<int> history(Drill drill) => [
              for (final r in store.drills)
                if (r.drill == drill) r.valueUs,
            ];
        String seconds(int us) => '${(us / 1e6).toStringAsFixed(1)}초';
        final captcha = _Drill(
          title: '보안문자',
          hint: '한 번에 맞히기',
          art: const _CaptchaArt(),
          history: history(Drill.captcha),
          format: seconds,
          onTap: () => QuickDrillScreen.open(context, Drill.captcha),
        );
        final seat = _Drill(
          title: '좌석 잡기',
          hint: '망설이지 않기',
          art: const _SeatArt(),
          history: history(Drill.seat),
          format: seconds,
          onTap: () => QuickDrillScreen.open(context, Drill.seat),
        );
        final rehearsal = _Drill(
          title: '실전 리허설',
          hint: '카운트다운부터 좌석까지',
          art: const _StepsArt(),
          history: history(Drill.rehearsal),
          format: seconds,
          onTap: () => RehearsalScreen.open(context),
        );

        final layout = AppLayout.of(context);
        final fold = layout.isBook ? layout.fold : null;
        final room = layout.size.height -
            MediaQuery.paddingOf(context).vertical -
            _frame;
        return PageFrame(
          title: '연습',
          subtitle: '실전은 한 번뿐이지만, 연습은 얼마든지 할 수 있어요.',
          maxWidth: fold == null ? 760 : double.infinity,
          children: [
            if (fold != null)
              _spread(
                context,
                fold,
                height: ((room - _gap) / 2).clamp(190.0, 320.0),
                hand: _HandCard(services: services),
                captcha: captcha,
                seat: seat,
                rehearsal: rehearsal,
              )
            else
              LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth >= 620;
                // 넓고 높은 화면에서는 그림을 키워 아래가 휑하지 않게 합니다.
                final double spare = wide ? math.max(0, room - _plain) : 0;
                final art = 78.0 + math.min(spare * .45, 118.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [
                    _HandCard(
                      services: services,
                      graphHeight: 92 + math.min(spare * .5, 170.0),
                    ),
                    Row(
                      spacing: _gap,
                      children: [
                        for (final drill in [
                          captcha,
                          seat,
                          if (wide) rehearsal,
                        ])
                          Expanded(
                              child: _DrillCard(drill: drill, artHeight: art)),
                      ],
                    ),
                    if (!wide) _DrillRow(drill: rehearsal),
                  ],
                );
              }),
          ],
        );
      },
    );
  }

  /// 책처럼 반쯤 접은 화면. 접힌 자리를 사이에 두고 양쪽에 두 장씩 놓습니다.
  Widget _spread(
    BuildContext context,
    Rect fold, {
    required double height,
    required Widget hand,
    required _Drill captcha,
    required _Drill seat,
    required _Drill rehearsal,
  }) {
    const margin = 14.0;
    final left = fold.left -
        MediaQuery.paddingOf(context).left -
        Gap.page -
        margin;
    Widget row(Widget a, Widget b) => SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: left, child: a),
              SizedBox(width: fold.width + margin * 2),
              Expanded(child: b),
            ],
          ),
        );
    return Column(
      spacing: _gap,
      children: [
        row(hand, _DrillCard(drill: captcha)),
        row(_DrillCard(drill: rehearsal), _DrillCard(drill: seat)),
      ],
    );
  }
}

/// 높이를 정하면 그만큼, 비우면 카드에 남는 자리를 모두 쓰는 그림.
Widget _artBox(double? height, Widget child) => height == null
    ? Expanded(child: SizedBox(width: double.infinity, child: child))
    : SizedBox(height: height, width: double.infinity, child: child);

/// 손끝의 버릇을 보여주고, 다시 잴 수 있는 큰 카드.
class _HandCard extends StatelessWidget {
  const _HandCard({required this.services, this.graphHeight});

  final AppServices services;
  final double? graphHeight;

  @override
  Widget build(BuildContext context) {
    final profile = services.store.tapProfile;
    final history = [
      for (final r in services.store.drills)
        if (r.drill == Drill.timing) r.valueUs,
    ];
    const colors = AppColors.dark;
    return Pressable(
      onTap: () => TimingScreen.open(context),
      scale: .98,
      child: Panel(
        color: Beam.paper,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('손끝 맞추기',
                          style: AppText.title.copyWith(color: colors.text)),
                      const SizedBox(height: 3),
                      Prose(
                        profile == null
                            ? '여덟 번만 누르면 내 버릇에 맞춰 신호를 옮겨 드려요.'
                            : '신호보다 평균 ${durationText(profile.upBiasUs)} '
                                '${profile.upBiasUs < 0 ? '먼저' : '뒤에'} 눌러요. '
                                '실전에 반영하고 있어요.',
                        style: AppText.body.copyWith(color: colors.textDim),
                      ),
                    ],
                  ),
                ),
                if (profile != null) ...[
                  const SizedBox(width: 14),
                  Text('±${(profile.sigmaUs / 1000).round()}ms',
                      style: AppText.digits(26,
                          weight: 700, width: 100, color: colors.text)),
                ],
              ],
            ),
            _artBox(
              graphHeight,
              LayoutBuilder(
                builder: (context, box) => history.length >= 3
                    ? Padding(
                        padding: EdgeInsets.symmetric(
                            vertical: 18 + (box.maxHeight - 92) * .12),
                        child: CustomPaint(painter: TrendPainter(history)),
                      )
                    // 높은 칸에서는 해가 글까지 튀어 오르지 않게 낮춥니다.
                    : Align(
                        alignment: Alignment.bottomCenter,
                        child: BouncingSun(
                          width: 200 + (box.maxHeight - 92) * .8,
                          height: 92 + (box.maxHeight - 92) * .56,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 연습 하나의 이름과 기록.
class _Drill {
  const _Drill({
    required this.title,
    required this.hint,
    required this.art,
    required this.history,
    required this.format,
    required this.onTap,
  });

  final String title;
  final String hint;
  final Widget art;
  final List<int> history;
  final String Function(int) format;
  final VoidCallback onTap;

  Widget words(AppColors colors) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: AppText.heading.copyWith(color: colors.text)),
          const SizedBox(height: 1),
          Text(
            history.isEmpty ? hint : '최고 ${format(history.reduce(math.min))}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption.copyWith(color: colors.textDim),
          ),
        ],
      );
}

/// 그림이 위에 있는 카드.
class _DrillCard extends StatelessWidget {
  const _DrillCard({required this.drill, this.artHeight});

  final _Drill drill;
  final double? artHeight;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: drill.onTap,
        child: Panel(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _artBox(artHeight, drill.art),
              const SizedBox(height: 14),
              drill.words(AppColors.of(context)),
            ],
          ),
        ),
      );
}

/// 그림이 글 옆에 있는 낮은 카드.
class _DrillRow extends StatelessWidget {
  const _DrillRow({required this.drill});

  final _Drill drill;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: drill.onTap,
        child: Panel(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(child: drill.words(AppColors.of(context))),
              const SizedBox(width: 10),
              SizedBox(height: 38, child: drill.art),
            ],
          ),
        ),
      );
}

class _CaptchaArt extends StatelessWidget {
  const _CaptchaArt();

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: LayoutBuilder(builder: (context, box) {
          // 글자가 겹치거나 잘리지 않는 크기로 그린 다음 칸에 맞춰 키웁니다.
          final aspect = box.maxWidth / math.max(1, box.maxHeight);
          final width = math.max(190.0, 104 * aspect);
          return FittedBox(
            child: SizedBox(
              width: width,
              height: width / aspect,
              child: const CustomPaint(
                  painter: CaptchaPainter(text: 'GOAL', seed: 11)),
            ),
          );
        }),
      );
}

/// 리허설의 네 단계: 카운트다운, 대기열, 보안문자, 좌석.
class _StepsArt extends StatelessWidget {
  const _StepsArt();

  static const _icons = [
    AppIcons.countdown,
    AppIcons.queue,
    AppIcons.puzzle,
    AppIcons.seat,
  ];
  static const _size = 38.0;
  static const _step = .78;

  @override
  Widget build(BuildContext context) {
    final edge = AppColors.of(context).surface;
    final aspect = 1 + (_icons.length - 1) * _step;
    return LayoutBuilder(
      builder: (context, box) => Center(
        widthFactor: 1,
        child: SizedBox(
          // 글 옆에 놓일 때는 제 크기로, 칸을 받으면 그 폭에 맞춰 키웁니다.
          height: box.maxWidth.isFinite
              ? math.min(box.maxWidth * .9 / aspect, 78)
              : _size,
          child: FittedBox(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, icon) in _icons.indexed)
                  Align(
                    widthFactor: i == _icons.length - 1 ? 1 : _step,
                    child: Container(
                      width: _size,
                      height: _size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Beam.colors[i],
                        border: Border.all(color: edge, width: 2.5),
                      ),
                      child: Icon(icon,
                          size: 17, color: const Color(0xFFFFFFFF)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SeatArt extends StatelessWidget {
  const _SeatArt();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SeatArtPainter(AppColors.of(context).fill));
}

class _SeatArtPainter extends CustomPainter {
  const _SeatArtPainter(this.idle);

  final Color idle;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = math.max(5, (size.height / 20).round());
    final cell = size.height / rows;
    final columns = (size.width / cell).floor();
    final left = (size.width - columns * cell) / 2;
    final random = math.Random(4);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final open = random.nextDouble() < .16;
        final shape = RRect.fromRectAndRadius(
          Rect.fromLTWH(left + c * cell + 1.6, r * cell + 1.6, cell - 3.2,
              cell - 3.2),
          Radius.circular(cell * .26),
        );
        canvas.drawRRect(
            shape,
            Paint()
              ..color = open
                  ? Color.lerp(Beam.colors[0], Beam.colors[2], r / rows)!
                  : idle);
      }
    }
  }

  @override
  bool shouldRepaint(_SeatArtPainter old) => old.idle != idle;
}

/// 기록이 좋아지는 모습. 아래로 내려갈수록 좋습니다.
class TrendPainter extends CustomPainter {
  TrendPainter(List<int> history)
      : values = history.sublist(math.max(0, history.length - 14));

  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    final hi = values.reduce(math.max).toDouble();
    final lo = values.reduce(math.min).toDouble();
    final span = math.max(hi - lo, hi * .2);
    Offset at(int i) => Offset(
          6 + (size.width - 12) * i / (values.length - 1),
          6 + (size.height - 12) * (1 - (values[i] - lo) / span),
        );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = at(i - 1), b = at(i);
      final x = (a.dx + b.dx) / 2;
      path.cubicTo(x, a.dy, x, b.dy, b.dx, b.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
            Offset.zero, Offset(size.width, 0), [Beam.colors[2], Beam.colors[0]]),
    );
    final last = at(values.length - 1);
    canvas
      ..drawCircle(last, 9, Paint()..color = const Color(0x40FFFFFF))
      ..drawCircle(last, 4.4, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(TrendPainter old) => old.values != values;
}
