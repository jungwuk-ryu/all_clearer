import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/time/sync_types.dart';
import '../../core/timing/opening.dart';
import '../../data/settings.dart';
import '../../live/live_session.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../widgets/buttons.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import '../widgets/toast.dart';
import 'checklist_sheet.dart';
import 'golden_sheet.dart';
import 'sync_sheet.dart';
import 'target_sheet.dart';

/// 지평선 아래의 조작 영역: 계기판 셋, 예매 페이지로 가는 버튼, 신호 켜고 끄기.
class LivePanel extends StatelessWidget {
  const LivePanel({super.key, required this.session});

  final LiveSession session;

  @override
  Widget build(BuildContext context) {
    final services = session.services;
    final settings = services.store.settings;
    final ticket = session.ticket;
    void change(Settings next) => services.store.settings = next;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: SyncGauge(session: session)),
              const SizedBox(width: 8),
              Expanded(
                child: Gauge(
                  value: !settings.golden
                      ? '꺼짐'
                      : services.store.tapProfile == null &&
                              ticket.nudgeUs == 0
                          ? '기본'
                          : signedText(session.golden.beatUs),
                  label: '골든 타이밍',
                  color: Beam.colors[2],
                  onTap: () => showAppSheet<void>(context,
                      builder: (_) => GoldenSheet(session: session)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ticket.opening.repeats
                    ? Gauge(
                        value: targetShort(ticket.opening as RepeatOpening),
                        label: '목표 시각',
                        color: Beam.colors[3],
                        onTap: () => showAppSheet<void>(context,
                            builder: (_) => TargetSheet(session: session)),
                      )
                    : Gauge(
                        value: '${ticket.doneCount}/${ticket.checklist.length}',
                        label: '오픈 준비',
                        color: ticket.doneCount == ticket.checklist.length
                            ? AppColors.dark.ready
                            : Beam.colors[3],
                        onTap: () => showAppSheet<void>(context,
                            builder: (_) => ChecklistSheet(session: session)),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (ticket.link != null) ...[
          AppButton(
            '예매 페이지 열기',
            icon: AppIcons.external,
            kind: ButtonKind.bright,
            onTap: () => openTicketSite(context, session),
          ),
          const SizedBox(height: 14),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 12,
          children: [
            _toggle(
              settings.sound,
              on: AppIcons.sound,
              off: AppIcons.soundOff,
              label: '소리',
              onTap: () => change(settings.copyWith(sound: !settings.sound)),
            ),
            if (services.cues.haptics.isAvailable)
              _toggle(
                settings.haptics,
                on: AppIcons.vibrate,
                off: AppIcons.vibrate,
                label: '진동',
                onTap: () =>
                    change(settings.copyWith(haptics: !settings.haptics)),
              ),
            _toggle(
              settings.voice,
              on: AppIcons.voice,
              off: AppIcons.voice,
              label: '음성 안내',
              onTap: () => change(settings.copyWith(voice: !settings.voice)),
            ),
            _toggle(
              settings.flash,
              on: AppIcons.flash,
              off: AppIcons.flash,
              label: '화면 번쩍임',
              onTap: () => change(settings.copyWith(flash: !settings.flash)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _toggle(
    bool value, {
    required IconData on,
    required IconData off,
    required String label,
    required VoidCallback onTap,
  }) =>
      GlassIconButton(
        value ? on : off,
        label: '$label ${value ? '끄기' : '켜기'}',
        active: value,
        onTap: onTap,
      );
}

/// 예매 페이지를 열면서 카운트다운을 작은 창으로 띄웁니다.
Future<void> openTicketSite(BuildContext context, LiveSession session) async {
  final services = session.services;
  final link = session.ticket.link;
  if (link == null) return;
  final pip = services.pip;
  final follow = services.store.settings.autoPip &&
      pip.isSupported &&
      !pip.active.value &&
      !kIsWeb &&
      session.phase != LivePhase.after;
  if (follow) await pip.enter(session.scene);
  final opened = await launchUrl(link, mode: LaunchMode.externalApplication)
      .catchError((Object _) => false);
  if (!opened && context.mounted) {
    showToast(context, '페이지를 열지 못했어요. 주소를 확인해 주세요.',
        icon: AppIcons.warningCircleFill);
  }
}

/// 숫자 하나와 이름 하나로 된 계기.
class Gauge extends StatelessWidget {
  const Gauge({
    super.key,
    required this.value,
    required this.label,
    required this.color,
    required this.onTap,
    this.busy = false,
  });

  final String value;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Pressable(
      onTap: onTap,
      label: '$label $value',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 13, 10, 12),
        decoration: ShapeDecoration(
          color: const Color(0x14FFFFFF),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0x12FFFFFF)),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: AppText.digits(20,
                    weight: 640, width: 98, color: colors.text),
              ),
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                _Dot(color: color, busy: busy),
                const SizedBox(width: 6),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: AppText.tiny.copyWith(color: colors.textDim),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({required this.color, required this.busy});

  final Color color;
  final bool busy;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 620));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Dot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.busy && !_blink.isAnimating) {
      _blink.repeat(reverse: true);
    } else if (!widget.busy) {
      _blink
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 1.0, end: .2).animate(_blink),
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
        ),
      );
}

/// 시계가 얼마나 정확한지 보여주는 계기. 재는 동안에는 오차가 좁혀지는 것이 보입니다.
class SyncGauge extends StatelessWidget {
  const SyncGauge({super.key, required this.session});

  final LiveSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session.state,
        builder: (context, _) {
          final state = session.state;
          final result = state.effective;
          final colors = AppColors.of(context);
          final now = session.services.clock.nowUs();
          final String value;
          final String label;
          if (state.isMeasuring && result == null) {
            final error = state.progress?.errorUs;
            value = error == null ? '···' : errorText(error);
            label = '시계 맞추는 중';
          } else if (state.borrowsStandard) {
            value = errorText(session.clock.errorAt(now));
            label = '표준시 기준';
          } else if (result == null ||
              result.verdict == ClockVerdict.deviceOnly) {
            value = '—';
            label = '기기 시계';
          } else {
            value = errorText(session.clock.errorAt(now));
            label = verdictText(result, state.basis, brief: true);
          }
          return Gauge(
            value: value,
            label: label,
            busy: state.isMeasuring,
            color: state.borrowsStandard && !state.isMeasuring
                ? colors.ready
                : verdictColor(result, colors, measuring: state.isMeasuring),
            onTap: () => showAppSheet<void>(context,
                builder: (_) => SyncSheet(
                    services: session.services,
                    source: session.ticket.source,
                    session: session)),
          );
        },
      );
}

Color verdictColor(SyncResult? result, AppColors colors,
        {bool measuring = false}) =>
    switch (result?.verdict) {
      null => measuring ? colors.accent : colors.textFaint,
      ClockVerdict.deviceOnly => colors.danger,
      ClockVerdict.unverified => colors.warn,
      _ => colors.ready,
    };
