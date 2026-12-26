import 'package:flutter/widgets.dart';

import '../../core/time/clock_fix.dart';
import '../../core/time/clock_service.dart';
import '../../core/time/sync_types.dart';
import '../../core/timing/countdown.dart';
import '../../core/timing/kst.dart';
import '../../core/timing/opening.dart';
import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../live/live_panel.dart';
import '../widgets/digits.dart';
import '../widgets/frame_clock.dart';
import '../widgets/horizon.dart';
import '../widgets/pressable.dart';
import '../widgets/site_mark.dart';
import '../widgets/stage.dart';
import '../widgets/surfaces.dart';
import '../widgets/ticket_shape.dart';

/// 가장 먼저 열리는 티켓. 지평선이 곧 뜯는 선입니다.
class HeroTicket extends StatefulWidget {
  const HeroTicket({
    super.key,
    required this.ticket,
    required this.onTap,
    this.onLongPress,
  });

  final Ticket ticket;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<HeroTicket> createState() => _HeroTicketState();
}

class _HeroTicketState extends State<HeroTicket> {
  late final AppServices _services = AppScope.of(context);

  ClockState get _state => _services.clocks.stateOf(widget.ticket.source);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _warmUp());
  }

  @override
  void didUpdateWidget(HeroTicket oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ticket.source != widget.ticket.source) _warmUp();
  }

  /// 하루 안에 열리는 티켓이면 들어가기 전에 미리 맞춰 둡니다. 멀리 남은 티켓 때문에
  /// 예매처 서버에 요청을 보내지는 않습니다.
  void _warmUp() {
    if (!mounted) return;
    final now = _services.nowUs();
    final open = widget.ticket.opening.nextUs(now);
    if (open == null || open - now > const Duration(days: 1).inMicroseconds) {
      return;
    }
    _state.sync();
  }

  @override
  Widget build(BuildContext context) {
    final ticket = widget.ticket;
    const colors = AppColors.dark;
    return Pressable(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      scale: .98,
      child: AppColorsScope(
        colors: colors,
        child: TicketStage(
          clock: () => _state.clock,
          openUs: (now) =>
              ticket.opening.nextUs(now - 600000000) ?? now,
          header: Row(
            children: [
              SiteMark(ticket.source, size: 26),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  // 이름을 적지 않은 티켓은 아래 제목이 곧 예매처입니다.
                  ticket.title.isEmpty ? '' : ticket.placeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(color: colors.text),
                ),
              ),
              ListenableBuilder(
                listenable: _state,
                builder: (context, _) => _pill(colors),
              ),
            ],
          ),
          footer: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ticket.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.heading.copyWith(
                          fontSize: 19, color: colors.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      openingText(ticket.opening, nowUs: _services.nowUs()),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body.copyWith(color: colors.textDim),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, color: Color(0xFFFFFFFF)),
                child: const Icon(AppIcons.arrowRight,
                    size: 21, color: Beam.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(AppColors colors) {
    final result = _state.effective;
    // 이미 맞춘 시계를 뒤에서 다시 재는 동안에는 지금의 오차를 그대로 보여줍니다.
    if (_state.isMeasuring && result == null) {
      return Pill('맞추는 중',
          dot: true, color: colors.accent, background: const Color(0x1FFFFFFF));
    }
    if (result == null || result.verdict == ClockVerdict.deviceOnly) {
      final now = _services.nowUs();
      final open = widget.ticket.opening;
      if (open is! OnceOpening) return const SizedBox.shrink();
      final days = daysBetween(instantOf(now), instantOf(open.atUs));
      return days <= 0
          ? const SizedBox.shrink()
          : Pill(days == 1 ? '내일' : '$days일 뒤',
              color: colors.textDim, background: const Color(0x1FFFFFFF));
    }
    return Pill(
      errorText(result.clock.errorAt(_services.clock.nowUs())),
      dot: true,
      color: verdictColor(result, colors),
      background: const Color(0x1FFFFFFF),
    );
  }
}

/// 지평선과 큰 숫자가 있는 어두운 티켓. 빈 화면에서도 같은 모양을 씁니다.
class TicketStage extends StatefulWidget {
  const TicketStage({
    super.key,
    required this.clock,
    required this.header,
    required this.footer,
    this.openUs,
    this.center,
    this.energy,
  });

  final ClockFix Function() clock;

  /// 지금(epoch µs)을 주면 다음 오픈 시각. 비우면 지금 시각을 보여줍니다.
  final int Function(int nowUs)? openUs;
  final Widget header;
  final Widget footer;
  final Widget? center;
  final double? energy;

  @override
  State<TicketStage> createState() => _TicketStageState();
}

class _TicketStageState extends State<TicketStage>
    with TickerProviderStateMixin, FrameClockMixin {
  static const _low = 258.0;
  static const _high = 330.0;

  final _digits = DigitCanvas();
  late final _horizon = HorizonState(energy: widget.energy ?? .3);
  late final _countdown = PlainCountdown(
    clock: () => widget.clock(),
    openUs: (now) => widget.openUs?.call(now) ?? now,
  );

  @override
  get frameSource => AppScope.of(context).clock;

  @override
  void initState() {
    super.initState();
    if (widget.energy == null) frame.addListener(_glow);
  }

  void _glow() {
    final hours = _countdown.leftUs(frame.nowUs) / 3.6e9;
    // 하루 전에는 어스름, 한 시간 전부터 눈에 띄게 밝아집니다.
    final energy = hours <= 0 ? .8 : .16 + .5 / (1 + hours * .8);
    _horizon.set(energy: (energy * 100).round() / 100);
  }

  @override
  void dispose() {
    _digits.dispose();
    _horizon.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    // 가로로 든 휴대폰처럼 낮은 창에서는 제목 아래에 카드가 다 들어올 만큼만 키웁니다.
    final room = MediaQuery.sizeOf(context).height -
        MediaQuery.viewPaddingOf(context).vertical -
        90;
    final most = room.clamp(_low, _high);
    return LayoutBuilder(builder: (context, box) {
      final height =
          (box.maxWidth * .74).clamp(_low, most) + 60 * (scale - 1);
      final cut = height - 92 * scale;
      return Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: Beam.paper,
          shape: TicketBorder(cut: cut, radius: 32),
        ),
        child: Horizon(
          state: _horizon,
          line: cut / height,
          ink: Beam.paper,
          child: Stack(
            children: [
              if (widget.center == null)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: StagePainter(
                        frame: frame,
                        countdown: _countdown,
                        canvasDigits: _digits,
                        showSun: false,
                        flash: false,
                        maxDigits: 118,
                        geometry: StageGeometry(
                          digits: Rect.fromLTRB(
                              26, 60, box.maxWidth - 26, cut - 22),
                          lineY: cut,
                          sunX: box.maxWidth / 2,
                        ),
                      ),
                    ),
                  ),
                )
              else
                Positioned.fromRect(
                  rect: Rect.fromLTRB(26, 60, box.maxWidth - 26, cut - 20),
                  child: Center(child: widget.center),
                ),
              Positioned(left: 20, right: 18, top: 18, child: widget.header),
              Positioned(
                left: 0,
                right: 0,
                top: cut - 1,
                child: const Perforation(color: Color(0x33FFFFFF), inset: 18),
              ),
              Positioned(
                left: 22,
                right: 18,
                top: cut,
                bottom: 0,
                child: widget.footer,
              ),
            ],
          ),
        ),
      );
    });
  }
}
