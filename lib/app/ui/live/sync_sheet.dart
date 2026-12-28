import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/time/boundary_sampler.dart';
import '../../core/time/sync_types.dart';
import '../../core/time/time_source.dart';
import '../../data/sites.dart';
import '../../live/live_session.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/ramp.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';
import '../widgets/prose.dart';

/// 이 시계를 믿어도 되는 이유.
class SyncSheet extends StatefulWidget {
  const SyncSheet({
    super.key,
    required this.services,
    required this.source,
    this.session,
  });

  final AppServices services;
  final TimeSource source;
  final LiveSession? session;

  @override
  State<SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends State<SyncSheet> {
  late final state = widget.services.clocks.stateOf(widget.source);

  /// 재는 동안 좁혀지는 과정.
  final List<int> _live = [];

  @override
  void initState() {
    super.initState();
    state.addListener(_collect);
  }

  @override
  void dispose() {
    state.removeListener(_collect);
    super.dispose();
  }

  void _collect() {
    final error = state.progress?.errorUs;
    if (state.isMeasuring && error != null) _live.add(error);
  }

  void _resync() {
    final session = widget.session;
    // 시트를 열어 둔 사이 오픈이 코앞으로 다가왔으면 버튼이 그렇다고 말합니다.
    if (session != null && !session.canResync) return setState(() {});
    _live.clear();
    unawaited(session != null
        ? session.resync()
        : state.sync(force: true));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.session ?? state,
        builder: (context, _) {
          final colors = AppColors.of(context);
          final session = widget.session;
          final result = session?.result ?? state.result;
          final steps = state.isMeasuring
              ? _live
              : result?.site?.steps ?? const <int>[];
          final now = widget.services.clock.nowUs();
          // 서로 다른 두 시계를 모두 알아야 고를 것이 있습니다.
          final canChoose = session != null &&
              result?.serverClock != null &&
              result?.standard != null;
          final error = state.isMeasuring && state.progress != null
              ? state.progress!.errorUs
              : result?.clock.errorAt(now);
          final (label, onTap) = state.isMeasuring
              ? ('맞추는 중…', null)
              : session?.canResync ?? true
                  ? ('다시 맞추기', _resync)
                  : ('곧 열려요. 이대로 셀게요', null);
          return SheetScaffold(
            title: '시계 확인',
            footer: AppButton(label, icon: AppIcons.refresh, onTap: onTap),
            children: [
              // 재기 시작할 때부터 자리를 잡아 두어 시트의 높이가 튀지 않게 합니다.
              if (steps.length > 1 ||
                  state.isMeasuring && widget.source is SiteSource) ...[
                SizedBox(
                  height: 128,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: FunnelPainter(
                      steps: steps,
                      total: state.isMeasuring ? math.max(14, steps.length) : steps.length,
                      label: colors.textFaint,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      error == null || result?.verdict == ClockVerdict.deviceOnly
                          ? '—'
                          : errorText(error),
                      style: AppText.digits(46,
                          weight: 720, width: 108, color: colors.text),
                    ),
                  ),
                  if (state.isMeasuring)
                    Pill('요청 ${state.progress?.requests ?? 0}번째',
                        dot: true, color: colors.accent),
                ],
              ),
              const SizedBox(height: 8),
              Prose(
                state.isMeasuring
                    ? '서버 시계의 초가 바뀌는 순간을 찾고 있어요.'
                    : verdictHeadline(result, widget.source,
                        borrowed: state.borrowsStandard),
                style: AppText.heading.copyWith(color: colors.text),
              ),
              const SizedBox(height: 4),
              Prose(
                state.isMeasuring
                    ? '요청을 보낼 때마다 오차가 줄어들어요. 몇 초면 끝나요.'
                    : switch (canChoose ? session.ticket.basis : null) {
                        ClockBasis.server => '아래에서 고른 대로 서버 시계로 세고 있어요.',
                        ClockBasis.standard => '아래에서 고른 대로 표준시로 세고 있어요.',
                        _ => verdictDetail(result,
                            borrowed: state.borrowsStandard,
                            canChoose: canChoose),
                      },
                style: AppText.body.copyWith(color: colors.textDim),
              ),
              if (!state.isMeasuring && result != null) ...[
                const SizedBox(height: 22),
                _Comparison(
                    services: widget.services, result: result),
                if (canChoose) ...[
                  const SizedBox(height: 22),
                  Text('기준 시계',
                      style: AppText.label.copyWith(color: colors.textDim)),
                  const SizedBox(height: 8),
                  Segmented<ClockBasis>(
                    value: session.ticket.basis,
                    items: const {
                      ClockBasis.auto: '자동',
                      ClockBasis.server: '서버',
                      ClockBasis.standard: '표준시',
                    },
                    onChanged: (basis) => session
                        .edit(session.ticket.copyWith(basis: basis)),
                  ),
                ],
              ],
            ],
          );
        },
      );
}

/// [borrowed]는 아직 재지 않아서 표준시로 대신하고 있는지입니다.
String verdictHeadline(SyncResult? result, TimeSource source,
    {bool borrowed = false}) {
  if (result == null) {
    return borrowed ? '지금은 한국 표준시로 세고 있어요.' : '아직 맞추지 않았어요.';
  }
  final name = nameOfSource(source);
  final ahead = result.serverAheadUs ?? 0;
  return switch (result.verdict) {
    ClockVerdict.matched => '$name 서버는 한국 표준시와 같아요.',
    ClockVerdict.lagging => result.site!.isSteady
        ? '$name 서버가 알려주는 시각은 표준시보다 ${durationText(ahead)} 늦어요.'
        : '서버 시계는 맞지만, 시각 표시가 늦게 바뀌어요.',
    ClockVerdict.skewed => '$name 서버는 표준시보다 '
        '${durationText(ahead)} ${ahead > 0 ? '빨라요' : '느려요'}.',
    ClockVerdict.unstable => '물어볼 때마다 다른 시각을 알려줘요.',
    ClockVerdict.unverified => '서버가 알려준 시각을 쓰고 있어요.',
    ClockVerdict.standardOnly => source is StandardSource
        ? '한국 표준시에 맞췄어요.'
        : '한국 표준시로 맞췄어요.',
    ClockVerdict.deviceOnly => source is DeviceSource
        ? '기기에 설정된 시계예요.'
        : '시계를 맞추지 못했어요.',
  };
}

/// [canChoose]는 바로 아래에 기준 시계를 고르는 칸이 있는지입니다.
String verdictDetail(SyncResult? result,
    {bool borrowed = false, bool canChoose = false}) {
  if (result == null) {
    return borrowed
        ? '아래 버튼을 누르면 이 서버의 시계도 재서 견주어 봐요.'
        : '아래 버튼을 눌러 맞춰 주세요.';
  }
  if (result.site != null && result.failure != null) {
    return '이번에는 서버가 대답하지 않아, 앞서 잰 값을 그대로 쓰고 있어요.';
  }
  final requests = result.site?.requests ?? 0;
  return switch (result.verdict) {
    ClockVerdict.matched =>
      '요청 $requests번으로 서버의 초가 바뀌는 순간을 찾아 표준시와 견주어 봤어요.',
    ClockVerdict.lagging => result.site!.isSteady
        ? '시각 표시를 1초에 한 번만 새로 쓰는 서버가 이렇게 보여요. 그래서 표준시를 따라요.'
            '${canChoose ? ' 서버 시계가 정말 느린 곳이라면 아래에서 서버로 바꿔 주세요.' : ''}'
        : '연결할 때마다 표시가 다르게 늦어서, 더 정확한 표준시를 따라요.',
    ClockVerdict.skewed => '오픈은 서버 시계로 이루어지므로 서버를 따라요.',
    ClockVerdict.unstable => '서버 여러 대의 시계가 제각각이라, 표준시를 따라요.',
    ClockVerdict.unverified =>
      '${result.standard == null ? '표준시 서버에 닿지 않아' : '표준시를 또렷하게 구하지 못해'} '
          '비교하지 못했어요. 네트워크를 바꿔 다시 맞춰 보세요.',
    ClockVerdict.standardOnly => switch (result.failure) {
        null => '여러 시간 서버에 동시에 물어 의견이 같은 값만 골랐어요.',
        SyncFailure.noDate || SyncFailure.staleDate =>
          '이 서버는 시각을 알려주지 않아요. 대부분의 예매처는 표준시와 같아요.',
        SyncFailure.offline || SyncFailure.timeout =>
          '서버가 대답하지 않아 표준시로 대신했어요.',
        SyncFailure.other => '서버를 재지 못해 표준시로 대신했어요.',
      },
    ClockVerdict.deviceOnly => result.source is DeviceSource
        ? '기기 시계는 보통 수십~수백 ms씩 어긋나 있어요.'
        : '인터넷 연결을 확인하고 다시 맞춰 주세요. 지금은 기기 시계를 보여드려요.',
  };
}

/// 표준시를 가운데 두고 서버와 내 기기가 얼마나 어긋났는지 견줍니다.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.services, required this.result});

  final AppServices services;
  final SyncResult result;

  @override
  Widget build(BuildContext context) {
    final standard = result.standard;
    final site = result.site;
    final server = result.serverAheadUs;
    final device = standard == null
        ? null
        : services.clocks.deviceClock().offsetUs - standard.clock.offsetUs;
    return RowGroup(
      children: [
        if (standard != null)
          _row(
            context,
            '한국 표준시',
            switch (standard.via) {
              StandardVia.ntp =>
                '시간 서버 ${standard.servers}곳 중 ${standard.agreed}곳이 일치',
              StandardVia.https =>
                '웹 서버 ${standard.servers}곳 중 ${standard.agreed}곳이 일치',
              StandardVia.relay => '올클러 중계 서버로 확인',
            },
            '기준',
          ),
        if (server != null)
          _row(
            context,
            '${nameOfSource(result.source)} 서버',
            '알려준 시각을 그대로 읽은 값',
            signedText(server),
          ),
        if (device != null)
          _row(context, '내 기기', '설정에 보이는 시계', signedText(device),
              warn: device.abs() > 100000),
        if (site != null)
          _row(
            context,
            '서버까지 왕복',
            '흔들림 ±${durationText(site.jitterUs)}',
            durationText(site.networkRttUs),
          ),
      ],
    );
  }

  Widget _row(BuildContext context, String title, String subtitle, String value,
      {bool warn = false}) {
    final colors = AppColors.of(context);
    return ListRow(
      title: title,
      subtitle: subtitle,
      trailing: Text(
        value,
        style: AppText.digits(17,
            weight: 620, width: 94, color: warn ? colors.warn : colors.text),
      ),
    );
  }
}

/// 요청을 보낼 때마다 오차가 좁혀지는 모습. 세로축은 로그 눈금입니다.
class FunnelPainter extends CustomPainter {
  const FunnelPainter({
    required this.steps,
    required this.total,
    required this.label,
  });

  final List<int> steps;
  final int total;
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final axis = Paint()
      ..color = label.withValues(alpha: .35)
      ..strokeWidth = 1;
    if (steps.isEmpty) {
      canvas.drawLine(Offset(0, mid), Offset(size.width, mid), axis);
      return;
    }
    double spread(int us) {
      final t = math.log(math.max(us, 1000) / 1000) / math.log(600);
      return 2 + (mid - 4) * t.clamp(0.0, 1.0);
    }

    final gap = size.width / math.max(1, total - 1);
    final upper = <Offset>[
      for (final (i, us) in steps.indexed) Offset(i * gap, mid - spread(us)),
    ];
    final path = Path()..moveTo(upper.first.dx, upper.first.dy);
    void curve(List<Offset> points) {
      for (var i = 1; i < points.length; i++) {
        final a = points[i - 1], b = points[i];
        final x = (a.dx + b.dx) / 2;
        path.cubicTo(x, a.dy, x, b.dy, b.dx, b.dy);
      }
    }

    curve(upper);
    final lower = [for (final p in upper.reversed) Offset(p.dx, size.height - p.dy)];
    path.lineTo(lower.first.dx, lower.first.dy);
    curve(lower);
    path.close();

    Paint beam(double alpha) => Paint()
      ..shader = Ramp.linear(
        Offset.zero,
        Offset(size.width, 0),
        [for (final c in Beam.colors) c.withValues(alpha: alpha)],
        const [0, .4, .75, 1],
      );
    canvas
      ..drawPath(path, beam(.32))
      ..drawLine(Offset(0, mid), Offset(size.width, mid), axis);
    final dot = beam(1);
    for (final p in upper.skip(1)) {
      canvas
        ..drawCircle(p, 2, dot)
        ..drawCircle(Offset(p.dx, size.height - p.dy), 2, dot);
    }
    final end = Offset(upper.last.dx.clamp(9, size.width - 9), mid);
    canvas
      ..drawCircle(end, 9, Paint()..color = const Color(0x40FFFFFF))
      ..drawCircle(end, 4.5, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(FunnelPainter old) =>
      old.steps.length != steps.length || old.total != total;
}
