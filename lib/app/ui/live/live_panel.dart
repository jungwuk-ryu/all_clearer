import 'dart:math' as math;

import 'package:flutter/widgets.dart';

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
import 'checklist_sheet.dart';
import 'golden_sheet.dart';
import 'sync_sheet.dart';
import 'target_sheet.dart';

/// 지평선 아래의 조작 영역: 계기판 셋, 예매 페이지로 가는 버튼, 신호 켜고 끄기.
class LivePanel extends StatelessWidget {
  const LivePanel({
    super.key,
    required this.session,
    required this.onOpen,
    this.onOpenBeside,
    required this.room,
  });

  /// 여유 있게 놓았을 때의 높이. [lines]는 게이지의 설명이 차지하는 줄, [text]는
  /// 기기에서 키운 글자의 배율입니다.
  static double heightFor({int lines = 1, double text = 1}) =>
      157 + (23 + 16 * lines) * text;

  final LiveSession session;

  /// 쓸 수 있는 높이. 모자라면 간격을 좁혀 다 보이게 합니다.
  final double room;

  /// 예매 페이지로 가기.
  final VoidCallback onOpen;

  /// 화면을 나눠 예매 페이지를 옆에 띄우기. 그럴 수 있는 넓은 화면에서만 있습니다.
  final VoidCallback? onOpenBeside;

  /// 게이지의 설명이 한 줄에 들어가지 않는 폭. 반쯤 접은 화면의 한쪽 칸이 이렇습니다.
  static const _narrow = 270.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final text = MediaQuery.textScalerOf(context).scale(1);
        final narrow = box.maxWidth < _narrow;
        // 글자를 키웠으면 넓은 자리에서도 두 줄이 낫습니다. 높이가 될 때만 그럽니다.
        final two = narrow ||
            box.maxWidth < _narrow * text &&
                room >= heightFor(lines: 2, text: text);
        final lines = two ? 2 : 1;
        final compact = room < heightFor(lines: lines, text: text);
        return MediaQuery.withClampedTextScaling(
          // 간격을 좁혀도 모자란 아주 낮은 창에서는 버튼이 가려지지 않을 만큼만
          // 글자를 키웁니다.
          maxScaleFactor: compact
              ? math.max(1, (room - 140) / (23 + 16 * lines))
              : double.infinity,
          child: Builder(
            builder: (context) => _content(context,
                narrow: narrow, lines: lines, compact: compact),
          ),
        );
      });

  Widget _content(BuildContext context,
      {required bool narrow, required int lines, required bool compact}) {
    final services = session.services;
    final settings = services.store.settings;
    final ticket = session.ticket;
    void change(Settings next) => services.store.settings = next;
    final gap = SizedBox(height: compact ? 8 : 14);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SyncGauge(
                    session: session, compact: compact, lines: lines),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Gauge(
                  value: !settings.golden
                      ? '꺼짐'
                      : services.store.tapProfile == null &&
                              ticket.nudgeUs == 0
                          ? '기본'
                          : signedText(session.golden.beatUs),
                  compact: compact,
                  lines: lines,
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
                        compact: compact,
                        lines: lines,
                        label: '목표 시각',
                        color: Beam.colors[3],
                        onTap: () => showAppSheet<void>(context,
                            builder: (_) => TargetSheet(session: session)),
                      )
                    : Gauge(
                        value: '${ticket.doneCount}/${ticket.checklist.length}',
                        compact: compact,
                        lines: lines,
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
        gap,
        if (ticket.link != null) ...[
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: AppButton(
                  '예매 페이지 열기',
                  icon: AppIcons.external,
                  kind: ButtonKind.bright,
                  onTap: onOpen,
                ),
              ),
              if (onOpenBeside != null && !narrow)
                GlassIconButton(
                  AppIcons.split,
                  label: '예매 페이지를 옆에 나란히 열기',
                  size: 54,
                  onTap: onOpenBeside,
                ),
            ],
          ),
          gap,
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

/// 숫자 하나와 이름 하나로 된 계기.
class Gauge extends StatelessWidget {
  const Gauge({
    super.key,
    required this.value,
    required this.label,
    required this.color,
    required this.onTap,
    this.busy = false,
    this.compact = false,
    this.lines = 1,
  });

  final String value;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool busy;
  final bool compact;

  /// 설명을 놓을 줄. 좁은 자리에서는 작게 줄이는 대신 두 줄로 나눕니다.
  final int lines;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Pressable(
      onTap: onTap,
      label: '$label $value',
      child: Container(
        padding: EdgeInsets.fromLTRB(
            lines > 1 ? 12 : 14, compact ? 9 : 13, 10, compact ? 8 : 12),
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
                      lines > 1 ? label.replaceFirst(' ', '\n') : label,
                      maxLines: lines,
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
  const SyncGauge({
    super.key,
    required this.session,
    this.compact = false,
    this.lines = 1,
  });

  final LiveSession session;
  final bool compact;
  final int lines;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final state = session.state;
          final result = session.result;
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
            label = verdictText(result, session.ticket.basis, brief: true);
          }
          return Gauge(
            value: value,
            label: label,
            busy: state.isMeasuring,
            compact: compact,
            lines: lines,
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
