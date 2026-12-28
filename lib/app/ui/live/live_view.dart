import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/time/sync_types.dart';
import '../../core/timing/countdown_text.dart';
import '../../data/settings.dart';
import '../../data/ticket.dart';
import '../../live/live_session.dart';
import '../design/app_icons.dart';
import '../design/layout.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../widgets/buttons.dart';
import '../widgets/digits.dart';
import '../widgets/frame_clock.dart';
import '../widgets/horizon.dart';
import '../widgets/sheet.dart';
import '../widgets/prose.dart';
import '../widgets/site_mark.dart';
import '../widgets/stage.dart';
import '../widgets/toast.dart';
import 'live_geometry.dart';
import 'live_horizon.dart';
import 'live_panel.dart';
import 'options_sheet.dart';
import 'result_panel.dart';

/// 카운트다운 화면의 본체. 전체 화면으로도, 넓은 화면의 오른쪽 칸으로도 씁니다.
class LiveView extends StatefulWidget {
  const LiveView({
    super.key,
    required this.session,
    this.onClose,
    this.onExpand,
  });

  final LiveSession session;

  /// 전체 화면일 때 돌아가기.
  final VoidCallback? onClose;

  /// 한 칸에 들어 있을 때 크게 보기.
  final VoidCallback? onExpand;

  @override
  State<LiveView> createState() => _LiveViewState();
}

class _LiveViewState extends State<LiveView>
    with TickerProviderStateMixin, FrameClockMixin {
  final _digits = DigitCanvas();
  late final LiveHorizon _horizon = LiveHorizon(widget.session, frame);

  LiveSession get session => widget.session;

  @override
  get frameSource => session.services.clock;

  @override
  void dispose() {
    _horizon.dispose();
    _digits.dispose();
    super.dispose();
  }

  void _toggleReadout() {
    HapticFeedback.selectionClick();
    final store = session.services.store;
    store.settings = store.settings.copyWith(
      readout: store.settings.readout == Readout.remaining
          ? Readout.clock
          : Readout.remaining,
    );
  }

  /// 안드로이드에서는 앱 화면이 통째로 작은 창이 되거나 반으로 나뉩니다. 목록 옆
  /// 한 칸에 들어 있을 때는 먼저 카운트다운만 남깁니다.
  Future<void> _standAlone() async {
    if (widget.onExpand == null) return;
    widget.onExpand!();
    await Future<void>.delayed(const Duration(milliseconds: 420));
  }

  /// 반으로 나눠도 양쪽 다 휴대폰만 한 화면인지. 펼친 폴드와 태블릿이 그렇습니다.
  bool _canSplit(BuildContext context) =>
      session.services.pages.canSplit &&
      MediaQuery.sizeOf(context).shortestSide >= 600;

  /// 예매 페이지를 엽니다. 카운트다운은 작은 창으로 그 위에 떠 있거나, [beside]면
  /// 바로 옆에 남습니다.
  Future<void> _openSite({bool beside = false}) async {
    final link = session.ticket.link;
    if (link == null) return;
    final services = session.services;
    final pip = services.pip;
    final follow = !beside &&
        services.store.settings.autoPip &&
        pip.isSupported &&
        !pip.active.value &&
        !kIsWeb &&
        session.phase != LivePhase.after;
    if (beside || follow && pip.showsApp) {
      await _standAlone();
    } else if (follow) {
      await pip.enter(session.scene);
    }
    final opened = await services.pages
        .open(link, follow: follow && pip.showsApp, beside: beside);
    if (!opened && mounted) {
      showToast(context, '페이지를 열지 못했어요. 주소를 확인해 주세요.',
          icon: AppIcons.warningCircleFill);
    }
  }

  Rect? _pipSource;

  /// 작은 창으로 줄어들 자리를 미리 알려 둡니다. 창의 물리 픽셀로 셉니다.
  void _tellPipSource(Rect rect, double ratio) {
    final source = Rect.fromLTRB(rect.left * ratio, rect.top * ratio,
        rect.right * ratio, rect.bottom * ratio);
    if (source == _pipSource) return;
    session.services.pip.setSource(_pipSource = source);
  }

  Future<void> _pip() async {
    final pip = session.services.pip;
    if (pip.active.value) return pip.exit();
    if (pip.showsApp) await _standAlone();
    final ok = await pip.enter(session.scene);
    if (!ok && mounted) {
      showToast(context, '작은 창을 띄우지 못했어요. 기기 설정에서 PIP 모드를 허용해 주세요.',
          icon: AppIcons.warningCircleFill);
    }
  }

  @override
  Widget build(BuildContext context) => AppColorsScope(
        colors: AppColors.dark,
        child: LayoutBuilder(builder: (context, box) {
          final size = box.biggest;
          final full = widget.onClose != null;
          final media = MediaQuery.of(context);
          final text = media.textScaler.scale(1);
          final geometry = LiveGeometry.of(
            size,
            full ? media.padding : const EdgeInsets.only(top: 8),
            fold: full ? AppLayout.of(context).fold : null,
            text: text,
          );
          if (full) {
            _tellPipSource(geometry.pipSource(size), media.devicePixelRatio);
          }
          return Horizon(
            state: _horizon,
            line: geometry.stage.lineY / size.height,
            child: ListenableBuilder(
              listenable: session,
              builder: (context, _) => _content(context, geometry),
            ),
          );
        }),
      );

  Widget _content(BuildContext context, LiveGeometry g) {
    final settings = session.services.store.settings;
    final phase = session.phase;
    // 마지막 순간에는 숫자와 해만 남깁니다.
    final quiet = phase == LivePhase.count || phase == LivePhase.open;
    final colors = AppColors.of(context);
    final asking = phase == LivePhase.after &&
        !session.ticket.opening.repeats &&
        !session.rehearsal;

    Widget calm(Widget child) => IgnorePointer(
          ignoring: quiet,
          child: AnimatedOpacity(
            duration: Motion.slow,
            opacity: quiet ? 0 : 1,
            child: child,
          ),
        );

    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: StagePainter(
                frame: frame,
                countdown: session,
                canvasDigits: _digits,
                geometry: g.stage,
                readout: settings.readout,
                maxDigits: g.maxDigits,
                flash: settings.flash,
              ),
            ),
          ),
        ),
        Positioned.fromRect(
          rect: g.stage.digits,
          child: Semantics(
            button: true,
            label: _spoken(),
            onTap: _toggleReadout,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: quiet ? null : _toggleReadout,
            ),
          ),
        ),
        Positioned.fromRect(
          rect: g.header,
          child: calm(_Header(
            session: session,
            titleWidth: g.flat ? null : g.titleWidth,
            onClose: widget.onClose,
            onExpand: widget.onExpand,
            onPip: session.services.pip.isSupported ? _pip : null,
          )),
        ),
        Positioned.fromRect(
          rect: g.clock,
          child: calm(ExcludeSemantics(child: _secondary(settings, colors))),
        ),
        Positioned.fromRect(
          rect: g.panel,
          child: calm(AnimatedSlide(
            duration: Motion.slow,
            curve: Motion.ease,
            offset: Offset(0, quiet ? .08 : 0),
            child: Align(
              alignment: g.side ? Alignment.bottomCenter : Alignment.topCenter,
              child: SingleChildScrollView(
                child: AnimatedSwitcher(
                  duration: Motion.normal,
                  child: asking
                      ? ResultPanel(session: session, room: g.panel.height)
                      : LivePanel(
                          session: session,
                          room: g.panel.height,
                          onOpen: _openSite,
                          onOpenBeside: _canSplit(context)
                              ? () => _openSite(beside: true)
                              : null,
                        ),
                ),
              ),
            ),
          )),
        ),
        Positioned.fromRect(
          rect: g.hint,
          child: IgnorePointer(
            child: AnimatedOpacity(
              // 빛이 차오르는 순간에는 바로 비켜 줍니다.
              duration: phase == LivePhase.open
                  ? const Duration(milliseconds: 80)
                  : Motion.slow,
              opacity: phase == LivePhase.count ? 1 : 0,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: Text(
                  '해가 선에 닿는 박자를 타다가${g.oneLine ? ' ' : '\n'}'
                  '빛이 켜지는 순간 ${session.ticket.style.act}',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: colors.textDim),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 큰 숫자 아래의 보조 정보. 큰 숫자가 남은 시간이면 서버 시각을, 반대면 남은
  /// 시간을 보여줍니다.
  Widget _secondary(Settings settings, AppColors colors) {
    final clock = session.services.clock;
    final remaining = settings.readout == Readout.remaining;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
            remaining
                ? switch (session.owner) {
                    ClockOwner.server => '서버 시각',
                    ClockOwner.standard => '표준시',
                    ClockOwner.device => '기기 시각',
                  }
                : '남은 시간',
            style: AppText.caption.copyWith(color: colors.textFaint)),
        const SizedBox(width: 8),
        TickingText(
          () {
            final now = clock.nowUs() + 33000;
            final server = session.clockUs(now);
            if (remaining) return serverClockText(server);
            final left = session.leftUs(now);
            return countdownText(left, left, nowUs: server).text;
          },
          style: AppText.digits(17,
              weight: 560, width: 92, color: colors.textDim),
        ),
      ],
    );
  }

  String _spoken() {
    final left = session.leftUs(session.services.clock.nowUs());
    if (left <= 0) return '열렸어요';
    return '오픈까지 ${spokenDuration(left)} 남았어요. 두 번 탭하면 표시를 바꿔요';
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.session,
    required this.titleWidth,
    required this.onClose,
    required this.onExpand,
    required this.onPip,
  });

  final LiveSession session;

  /// 버튼 아래에 놓는 제목의 폭. null이면 제목을 버튼 줄에 나란히 놓습니다.
  final double? titleWidth;
  final VoidCallback? onClose;
  final VoidCallback? onExpand;
  final VoidCallback? onPip;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ticket = session.ticket;
    final when = session.rehearsal
        ? '실전 리허설'
        : openingText(ticket.opening,
            nowUs: session.clockUs(session.services.clock.nowUs()));
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (onClose != null)
                GlassIconButton(AppIcons.caretLeft,
                    label: '돌아가기', onTap: onClose),
              if (onExpand != null)
                GlassIconButton(AppIcons.expand,
                    label: '크게 보기', onTap: onExpand),
              const SizedBox(width: 12),
              Expanded(
                // 버튼 줄의 높이는 정해져 있으므로, 여기서는 글자를 키우지 않습니다.
                child: titleWidth == null
                    ? MediaQuery.withNoTextScaling(
                        child: _title(colors, ticket, when, AppText.heading,
                            gap: 1))
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 12),
              if (onPip != null)
                ValueListenableBuilder(
                  valueListenable: session.services.pip.active,
                  builder: (context, active, _) => GlassIconButton(
                    AppIcons.pip,
                    label: active ? '작은 창 닫기' : '작은 창으로 띄우기',
                    color: active ? colors.accent : null,
                    onTap: onPip,
                  ),
                ),
              const SizedBox(width: 10),
              GlassIconButton(
                AppIcons.more,
                label: '더 보기',
                onTap: () => showAppSheet<void>(
                  context,
                  builder: (_) => OptionsSheet(
                    session: session,
                    onGone: onClose,
                  ),
                ),
              ),
            ],
          ),
          if (titleWidth case final width?) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: width,
              child: _fits(context, ticket.displayTitle, width)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: _title(colors, ticket, when, AppText.title),
                    )
                  : _title(colors, ticket, when, AppText.heading,
                      gap: 3, lines: 2),
            ),
          ],
        ],
      ),
    );
  }

  /// 제목이 큰 글씨로 한 줄에 들어가는지. 넘치면 작게 두 줄로 적습니다.
  static bool _fits(BuildContext context, String title, double width) {
    final painter = TextPainter(
      text: TextSpan(text: title, style: AppText.title),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final fits = painter.width <= width;
    painter.dispose();
    return fits;
  }

  Widget _title(AppColors colors, Ticket ticket, String when, TextStyle style,
          {double gap = 4, int lines = 1}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SiteMark(ticket.source, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ticket.title.isEmpty ? when : '${ticket.placeName} · $when',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(color: colors.textDim),
                ),
              ),
            ],
          ),
          SizedBox(height: gap),
          Semantics(
            header: true,
            child: TitleText(
              ticket.displayTitle,
              maxLines: lines,
              style: style.copyWith(color: colors.text),
            ),
          ),
        ],
      );
}
