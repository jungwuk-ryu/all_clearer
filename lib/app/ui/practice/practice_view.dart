import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../page_frame.dart';
import '../widgets/pressable.dart';
import '../widgets/surfaces.dart';
import 'captcha.dart';
import 'quick_drills.dart';
import 'rehearsal_screen.dart';
import 'timing_screen.dart';
import '../widgets/prose.dart';

/// 연습 탭.
class PracticeView extends StatelessWidget {
  const PracticeView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        List<int> history(Drill drill) => [
              for (final r in store.drills)
                if (r.drill == drill) r.valueUs,
            ];
        String seconds(int us) => '${(us / 1e6).toStringAsFixed(1)}초';
        return PageFrame(
          title: '연습',
          subtitle: '실전은 한 번뿐이지만, 연습은 얼마든지 할 수 있어요.',
          children: [
            _HandCard(services: AppScope.of(context)),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, box) {
              final columns = box.maxWidth >= 620 ? 3 : 2;
              const gap = 12.0;
              final width = (box.maxWidth - gap * (columns - 1)) / columns;
              final cards = [
                _DrillCard(
                  title: '보안문자',
                  hint: '한 번에 맞히기',
                  art: const _CaptchaArt(),
                  history: history(Drill.captcha),
                  format: seconds,
                  onTap: () => QuickDrillScreen.open(context, Drill.captcha),
                ),
                _DrillCard(
                  title: '좌석 잡기',
                  hint: '망설이지 않기',
                  art: const _SeatArt(),
                  history: history(Drill.seat),
                  format: seconds,
                  onTap: () => QuickDrillScreen.open(context, Drill.seat),
                ),
              ];
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final card in cards) SizedBox(width: width, child: card),
                  SizedBox(
                    width: columns == 3 ? width : box.maxWidth,
                    child: _RehearsalCard(
                      history: history(Drill.rehearsal),
                      tall: columns == 3,
                    ),
                  ),
                ],
              );
            }),
          ],
        );
      },
    );
  }
}

/// 손끝의 버릇을 보여주고, 다시 잴 수 있는 큰 카드.
class _HandCard extends StatelessWidget {
  const _HandCard({required this.services});

  final AppServices services;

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
        color: const Color(0xFF12141D),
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
            SizedBox(
              height: 92,
              width: double.infinity,
              child: history.length >= 3
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(0, 18, 0, 18),
                      child: CustomPaint(painter: TrendPainter(history)),
                    )
                  : const Center(
                      child: BouncingSun(width: 200, height: 92),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrillCard extends StatelessWidget {
  const _DrillCard({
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

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final best = history.isEmpty ? null : history.reduce(math.min);
    return Pressable(
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 78, width: double.infinity, child: art),
            const SizedBox(height: 14),
            Text(title, style: AppText.heading.copyWith(color: colors.text)),
            const SizedBox(height: 1),
            Text(
              best == null ? hint : '최고 ${format(best)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(color: colors.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

class _RehearsalCard extends StatelessWidget {
  const _RehearsalCard({required this.history, required this.tall});

  final List<int> history;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final best = history.isEmpty ? null : history.reduce(math.min);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('실전 리허설', style: AppText.heading.copyWith(color: colors.text)),
        const SizedBox(height: 1),
        Text(
          best == null
              ? '카운트다운부터 좌석까지'
              : '최고 ${(best / 1e6).toStringAsFixed(1)}초',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.caption.copyWith(color: colors.textDim),
        ),
      ],
    );
    const icons = [
      AppIcons.countdown,
      AppIcons.queue,
      AppIcons.puzzle,
      AppIcons.seat,
    ];
    final art = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, icon) in icons.indexed)
          Align(
            widthFactor: i == icons.length - 1 ? 1 : .78,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Beam.colors[i],
                border: Border.all(color: colors.surface, width: 2.5),
              ),
              child: Icon(icon, size: 17, color: const Color(0xFFFFFFFF)),
            ),
          ),
      ],
    );
    return Pressable(
      onTap: () => RehearsalScreen.open(context),
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: tall
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                      height: 78,
                      child:
                          Align(alignment: Alignment.centerLeft, child: art)),
                  const SizedBox(height: 14),
                  words,
                ],
              )
            : Row(
                children: [
                  Expanded(child: words),
                  const SizedBox(width: 10),
                  art,
                ],
              ),
      ),
    );
  }
}

class _CaptchaArt extends StatelessWidget {
  const _CaptchaArt();

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: 200,
            height: 104,
            child: CustomPaint(painter: CaptchaPainter(text: 'GOAL', seed: 11)),
          ),
        ),
      );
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
    const rows = 5;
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
