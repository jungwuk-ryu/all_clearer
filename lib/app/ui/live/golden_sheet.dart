import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../core/timing/golden_timing.dart';
import '../../live/live_session.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../practice/timing_screen.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';
import '../widgets/prose.dart';

/// 언제 누르는 것이 가장 유리한지, 왜 그런지.
class GoldenSheet extends StatelessWidget {
  const GoldenSheet({super.key, required this.session});

  final LiveSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final colors = AppColors.of(context);
          final store = session.services.store;
          final settings = store.settings;
          final golden = session.golden;
          final profile = store.tapProfile;
          final ticket = session.ticket;
          // 버튼이 켜져야 누를 수 있는 곳에서는 요청을 미리 보낼 수 없습니다.
          final waits = ticket.style == OpenStyle.button;
          return SheetScaffold(
            title: '골든 타이밍',
            children: [
              if (settings.golden) ...[
                SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: GoldenPainter(
                      golden: golden,
                      colors: colors,
                      moment: waits ? '누름' : '도착',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Prose(_headline(golden),
                    style: AppText.heading.copyWith(color: colors.text)),
                const SizedBox(height: 4),
                Prose(
                  '박자에 맞춰 누르면 요청이 오픈 '
                  '${durationText(golden.expectedDelayUs)} 뒤쯤 서버에 닿아요. '
                  '${waits ? '켜지기 전에 눌러' : '먼저 닿아서'} 헛수고할 확률은 '
                  '${_percent(golden.earlyRisk)}예요.',
                  style: AppText.body.copyWith(color: colors.textDim),
                ),
                const SizedBox(height: 20),
                RowGroup(
                  children: [
                    ListRow(
                      title: '내 손끝',
                      subtitle: profile == null
                          ? '한 번 재 두면 버릇만큼 신호를 옮겨 드려요'
                          : '박자보다 ${durationText(profile.upBiasUs)} '
                              '${profile.upBiasUs < 0 ? '일찍' : '늦게'} 눌러요 · '
                              '흔들림 ±${durationText(profile.sigmaUs)}',
                      trailing: Text(profile == null ? '재기' : '다시 재기',
                          style: AppText.label.copyWith(color: colors.accent)),
                      onTap: () => TimingScreen.open(context),
                    ),
                    _value(
                      colors,
                      '서버까지 가는 시간',
                      waits ? '켜진 뒤에 출발해서 앞당길 수 없어요' : '그만큼 미리 보내요',
                      waits
                          ? durationText(golden.lagUs)
                          : signedText(-golden.travelUs),
                    ),
                    _value(
                      colors,
                      '안전 여유',
                      waits ? '버튼이 켜지기 전에 누르지 않게' : '오픈보다 먼저 닿지 않게',
                      signedText(golden.marginUs),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                const SectionTitle('어떻게 열리나요?'),
                for (final style in OpenStyle.values) ...[
                  StyleOption(
                    style: style,
                    selected: ticket.style == style,
                    onTap: () => session.edit(ticket.copyWith(style: style)),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 18),
              ],
              SectionTitle(
                '직접 조절',
                trailing: Text(
                  signedText(ticket.nudgeUs),
                  style: AppText.digits(18,
                      weight: 640, width: 98, color: colors.text),
                ),
              ),
              CenterSlider(
                label: '신호를 앞당기거나 늦추기',
                value: ticket.nudgeUs ~/ 1000,
                max: 500,
                step: 10,
                onChanged: (ms) =>
                    session.edit(ticket.copyWith(nudgeUs: ms * 1000)),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('일찍',
                      style: AppText.caption.copyWith(color: colors.textFaint)),
                  Text('늦게',
                      style: AppText.caption.copyWith(color: colors.textFaint)),
                ],
              ),
              const SizedBox(height: 18),
              RowGroup(
                children: [
                  ListRow(
                    title: '자동으로 계산하기',
                    subtitle: settings.golden
                        ? '네트워크와 손끝에 맞춰 신호를 옮겨요'
                        : '신호를 오픈 시각에 그대로 울려요',
                    trailing: AppSwitch(
                      label: '골든 타이밍 자동 계산',
                      value: settings.golden,
                      onChanged: (v) =>
                          store.settings = settings.copyWith(golden: v),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );

  Widget _value(
          AppColors colors, String title, String subtitle, String value) =>
      ListRow(
        title: title,
        subtitle: subtitle,
        trailing: Text(value,
            style: AppText.digits(17,
                weight: 620, width: 94, color: colors.text)),
      );

  String _headline(GoldenTiming golden) {
    final ms = (golden.beatUs / 1000).round();
    if (ms.abs() < 3) return '신호는 오픈 시각에 맞춰 울려요.';
    return '신호는 오픈 ${durationText(golden.beatUs)} '
        '${ms > 0 ? '뒤에' : '전에'} 울려요.';
  }

  String _percent(double p) =>
      p < .01 ? '1% 미만' : '${(p * 100).round()}%';
}

/// 여는 방식 고르기.
class StyleOption extends StatelessWidget {
  const StyleOption({
    super.key,
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final OpenStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Pressable(
      onTap: onTap,
      haptic: true,
      selected: selected,
      scale: .985,
      child: AnimatedContainer(
        duration: Motion.quick,
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        decoration: ShapeDecoration(
          color: selected
              ? colors.accent.withValues(alpha: colors.isDark ? .20 : .09)
              : colors.fill,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? colors.accent : const Color(0x00000000),
              width: 1.6,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(style.label,
                      style: AppText.bodyStrong.copyWith(color: colors.text)),
                  Prose(style.hint,
                      style: AppText.caption.copyWith(color: colors.textDim)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              selected ? AppIcons.checkCircleFill : AppIcons.circle,
              size: 22,
              color: selected ? colors.accent : colors.textFaint,
            ),
          ],
        ),
      ),
    );
  }
}

/// 요청이 서버에 닿는(또는 버튼을 누르는) 시각의 분포를 오픈 순간과 견줍니다.
class GoldenPainter extends CustomPainter {
  const GoldenPainter({
    required this.golden,
    required this.colors,
    required this.moment,
  });

  final GoldenTiming golden;
  final AppColors colors;

  /// 분포가 무엇의 시각인지.
  final String moment;

  @override
  void paint(Canvas canvas, Size size) {
    final arrival = golden.marginUs + golden.nudgeUs;
    final sigma = math.max(golden.sigmaUs, 6000).toDouble();
    // 분포 전체와 오픈 순간이 함께 보이도록 가로 범위를 정합니다.
    final lo = math.min(-90000.0, arrival - sigma * 3.4);
    final hi = math.max(170000.0, arrival + sigma * 3.6);
    double x(double us) => (us - lo) / (hi - lo) * size.width;
    final base = size.height - 34;
    final top = 20.0;
    final open = x(0);

    // 오픈 전은 헛수고가 되는 구간입니다.
    canvas.drawRect(
      Rect.fromLTRB(0, top, open, base),
      Paint()
        ..shader = ui.Gradient.linear(Offset(open - 90, 0), Offset(open, 0), [
          colors.danger.withValues(alpha: 0),
          colors.danger.withValues(alpha: .13),
        ]),
    );

    final bell = Path()..moveTo(0, base);
    const n = 96;
    for (var i = 0; i <= n; i++) {
      final us = lo + (hi - lo) * i / n;
      final z = (us - arrival) / sigma;
      bell.lineTo(x(us), base - (base - top - 14) * math.exp(-z * z / 2));
    }
    bell
      ..lineTo(size.width, base)
      ..close();
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(open, 0, size.width, size.height))
      ..drawPath(
          bell,
          Paint()
            ..shader = ui.Gradient.linear(Offset(open, 0),
                Offset(size.width, 0), [Beam.colors[0], Beam.colors[2]]))
      ..restore()
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, open, size.height))
      ..drawPath(bell, Paint()..color = colors.danger)
      ..restore()
      ..drawLine(
          Offset(0, base),
          Offset(size.width, base),
          Paint()
            ..color = colors.line
            ..strokeWidth = 1.5)
      ..drawLine(
          Offset(open, top - 6),
          Offset(open, base + 6),
          Paint()
            ..color = colors.text
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round);
    _label(canvas, '오픈', Offset(open, 0), colors.text, size);

    final beat = x(golden.beatUs.toDouble());
    canvas
      ..drawCircle(Offset(beat, base), 11,
          Paint()..color = colors.accent.withValues(alpha: .25))
      ..drawCircle(Offset(beat, base), 6, Paint()..color = colors.accent)
      ..drawCircle(Offset(beat, base), 2.4,
          Paint()..color = const Color(0xFFFFFFFF));
    _label(canvas, '신호', Offset(beat, base + 14), colors.accent, size);

    final peak = x(arrival.toDouble());
    if ((peak - beat).abs() > 46) {
      _label(canvas, moment, Offset(peak, base + 14), colors.textDim, size);
    }
  }

  void _label(Canvas canvas, String text, Offset at, Color color, Size size) {
    final painter = TextPainter(
      text: TextSpan(
          text: text, style: AppText.tiny.copyWith(color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx =
        (at.dx - painter.width / 2).clamp(0.0, size.width - painter.width);
    painter
      ..paint(canvas, Offset(dx, at.dy))
      ..dispose();
  }

  @override
  bool shouldRepaint(GoldenPainter old) =>
      old.golden != golden || old.colors != colors || old.moment != moment;
}
