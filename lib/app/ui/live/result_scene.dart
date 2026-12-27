import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/cue/cue_plan.dart';
import '../../core/timing/kst.dart';
import '../../core/timing/opening.dart';
import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/layout.dart';
import '../design/system_bars.dart';
import '../design/tokens.dart';
import '../editor/ticket_editor.dart';
import '../routes.dart';
import '../widgets/buttons.dart';
import '../widgets/horizon.dart';
import '../widgets/stub_card.dart';
import '../widgets/toast.dart';
import '../widgets/prose.dart';

/// 끝난 티켓을 뜯어 티켓북에 넣습니다.
Future<void> finishTicket(
  BuildContext context,
  Ticket ticket, {
  required int openedAtUs,
  required StubResult result,
}) async {
  final services = AppScope.of(context);
  final stub = Stub(
    id: ticket.id,
    title: ticket.displayTitle,
    place: ticket.placeName,
    openedAtUs: openedAtUs,
    result: result,
    category: ticket.category,
    color: ticket.site?.color,
  );
  services.store
    ..saveStub(stub)
    ..removeTicket(ticket.id);
  services.telemetry.log('finish_ticket', {'result': result.name});
  final route = SceneRoute<void>(
      builder: (_) => ResultScene(stub: stub, ticket: ticket));
  final navigator = Navigator.of(context, rootNavigator: true);
  // 카운트다운 화면에서 답했으면 결과가 그 자리를 대신합니다. 목록이나 그 옆 칸에서
  // 답했으면 위에 올립니다. 목록까지 바꿔 버리면 돌아갈 곳이 없습니다.
  if (ModalRoute.of(context)?.isFirst ?? true) {
    await navigator.push(route);
  } else {
    await navigator.pushReplacement(route);
  }
}

Future<void> openTicketLink(BuildContext context, Ticket ticket) async {
  final link = ticket.link;
  if (link == null) return;
  final opened = await AppScope.of(context).pages.open(link);
  if (!opened && context.mounted) {
    showToast(context, '페이지를 열지 못했어요. 주소를 확인해 주세요.',
        icon: AppIcons.warningCircleFill);
  }
}

/// 결과 화면의 자리. 티켓의 뜯는 선이 언제나 지평선에 놓입니다. 세워 둔 화면에서는
/// 접힌 자리에서 뜯깁니다.
@immutable
class ResultGeometry {
  const ResultGeometry._(this.lineY, this.card, this.words, this.align,
      {this.row = false});

  final double lineY;
  final Rect card;
  final Rect words;

  /// 글과 버튼을 [words]의 어디에 붙일지. 티켓 아래에서는 위에, 티켓 옆에서는
  /// 지평선 위에 세웁니다. 낮은 창에서는 그럴 높이가 없어 가운데에 둡니다.
  final Alignment align;

  /// 두 버튼을 나란히 놓을지. 쌓을 높이가 모자랄 때 그럽니다.
  final bool row;

  static ResultGeometry of(BuildContext context, {required bool won}) {
    final layout = AppLayout.of(context);
    // 글과 버튼에 필요한 높이. 놓쳤을 때는 취소표 이야기와 버튼이 더 있습니다.
    final text = MediaQuery.textScalerOf(context).scale(1);
    final most = 146 + 116 * text;
    final need = won ? 82 + 61 * text : most;
    final pad = MediaQuery.paddingOf(context);
    final size = layout.size;
    final left = pad.left + 24;
    final right = size.width - pad.right - 24;
    final top = pad.top + 14;
    final bottom = size.height - math.max(pad.bottom, 12) - 12;
    const over = 1.36 * .60;
    const under = 1.36 * .40;
    // 티켓 아랫단과 글 사이.
    const apart = 44.0;

    ResultGeometry at(double lineY, double width, double x,
        {({double left, double right})? beside, bool row = false}) {
      final card = Rect.fromLTWH(x - width / 2,
          lineY - StubCard.cutFor(width), width, StubCard.heightFor(width));
      if (beside != null) {
        final stands = lineY - 26 - top >= need;
        return ResultGeometry._(
          lineY,
          card,
          Rect.fromLTRB(
              beside.left, top, beside.right, stands ? lineY - 26 : bottom),
          stands ? Alignment.bottomCenter : Alignment.center,
          // 글이 한 줄 더 늘어나도 버튼이 밀려나지 않아야 합니다.
          row: !won && !stands && bottom - top < most + 24 * text,
        );
      }
      final box = math.min(right - left, 400.0);
      return ResultGeometry._(
        lineY,
        card,
        Rect.fromLTRB(x - box / 2, math.min(card.bottom + apart, bottom),
            x + box / 2, bottom),
        Alignment.topCenter,
        row: row,
      );
    }

    if (layout.isTabletop) {
      final lineY = layout.fold!.center.dy;
      double width(double words) => math
          .min((lineY - top) / over, (bottom - lineY - apart - words) / under)
          .clamp(150, 300);
      // 버튼을 쌓아서 티켓이 너무 작아지면 나란히 놓고 그만큼 티켓을 키웁니다.
      final row = !won && width(need) < 200;
      return at(lineY, width(row ? need - 64 : need), (left + right) / 2,
          row: row);
    }
    if (layout.isBook || size.width > size.height) {
      final lineY = size.height * .58;
      final width =
          math.min((lineY - top - 10) / over, (bottom - lineY - 20) / under);
      final card = width.clamp(140.0, 300.0);
      if (layout.fold case final fold?) {
        final box = math.min(right - fold.right - 40, 340.0);
        final x = (fold.right + right) / 2;
        return at(lineY, card, (left + fold.left) / 2,
            beside: (left: x - box / 2, right: x + box / 2));
      }
      final box = math.min(right - left - card - 44, 340.0);
      final start = (left + right - card - 56 - box) / 2;
      final words = start + card + 56;
      return at(lineY, card, start + card / 2,
          beside: (left: words, right: words + box));
    }
    // 글과 버튼 자리를 먼저 떼어 놓고, 남은 곳에 티켓을 키웁니다.
    final room = bottom - top - most - apart;
    final width = math.min(size.height * .34, room / 1.36).clamp(150.0, 300.0);
    final lineY = math.max(
        top + width * over,
        math.min(
            size.height * .5, bottom - most - apart - width * under));
    return at(lineY, width, (left + right) / 2);
  }
}

/// 도장을 찍고 티켓을 뜯는 장면.
class ResultScene extends StatefulWidget {
  const ResultScene({super.key, required this.stub, required this.ticket});

  final Stub stub;
  final Ticket ticket;

  @override
  State<ResultScene> createState() => _ResultSceneState();
}

class _ResultSceneState extends State<ResultScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _show = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2300));
  late final HorizonState _horizon =
      HorizonState(energy: widget.stub.success ? .55 : .16);
  bool _stamped = false;
  bool _torn = false;

  bool get _won => widget.stub.success;

  static double _part(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  void initState() {
    super.initState();
    _show.addListener(_cues);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_show.isDismissed) {
      MediaQuery.disableAnimationsOf(context)
          ? _show.value = 1
          : _show.forward();
    }
  }

  void _cues() {
    final t = _show.value;
    final services = AppScope.of(context);
    if (_won && !_stamped && t >= .40) {
      _stamped = true;
      HapticFeedback.heavyImpact();
      if (services.store.settings.haptics) {
        services.cues.haptics.play(CueKind.beat);
      }
    }
    if (!_torn && t >= .62) {
      _torn = true;
      HapticFeedback.mediumImpact();
    }
  }

  @override
  void dispose() {
    _show.dispose();
    _horizon.dispose();
    super.dispose();
  }

  Future<void> _again() async {
    final ticket = widget.ticket;
    final open = instantOf(widget.stub.openedAtUs).inKst;
    // NOL 티켓은 오전, 나머지는 자정 무렵이라는 후기가 많습니다. 어디까지나
    // 출발점일 뿐이고, 시각은 사용자가 확인해 고칩니다.
    final morning = ticket.site?.host == 'nol.yanolja.com';
    final next = kst(open.year, open.month, open.day, morning ? 9 : 0)
        .add(const Duration(days: 2));
    final saved = await TicketEditor.open(
      context,
      draft: Ticket(
        id: 't${DateTime.now().microsecondsSinceEpoch}',
        title: '${ticket.displayTitle} 취소표',
        source: ticket.source,
        opening: OnceOpening.at(next),
        category: ticket.category,
        style: ticket.style,
        url: ticket.url,
        reminders: ticket.reminders,
        createdAtUs: AppScope.of(context).nowUs(),
      ),
    );
    if (saved != null && mounted) {
      showToast(context, '취소표 티켓을 만들었어요');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = ResultGeometry.of(context, won: _won);
    return AppColorsScope(
      colors: AppColors.dark,
      child: SystemBars(
        over: Beam.ink,
        child: Horizon(
          state: _horizon,
          line: g.lineY / MediaQuery.sizeOf(context).height,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: g.card,
                child: AnimatedBuilder(
                  animation: _show,
                  builder: (context, _) => _card(g.card.width),
                ),
              ),
              Positioned.fromRect(
                rect: g.words,
                child: FadeTransition(
                  opacity: CurvedAnimation(
                      parent: _show, curve: const Interval(.76, 1)),
                  child: Align(
                    alignment: g.align,
                    child: SingleChildScrollView(
                        child: Builder(
                            builder: (context) => _words(context, g.row))),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(double width) {
    final t = _show.value;
    final enter = Curves.easeOutBack.transform(_part(t, 0, .26));
    return Opacity(
      opacity: _part(t, 0, .10),
      child: Transform.translate(
        offset: Offset(0, 60 * (1 - enter)),
        child: Transform.scale(
          scale: .86 + .14 * enter,
          child: StubCard(
            stub: widget.stub,
            width: width,
            stamp: Curves.easeIn.transform(_part(t, .32, .40)),
            tear: Curves.easeOutBack.transform(_part(t, .62, .82)),
          ),
        ),
      ),
    );
  }

  Widget _words(BuildContext context, bool row) {
    final colors = AppColors.of(context);
    final again = AppButton('취소표에 다시 도전',
        icon: AppIcons.refresh, kind: ButtonKind.bright, onTap: _again);
    final close = AppButton('닫기',
        kind: _won ? ButtonKind.bright : ButtonKind.neutral,
        onTap: () => Navigator.pop(context));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _won ? '축하해요!' : '수고했어요',
          style: AppText.display.copyWith(color: colors.text),
        ),
        const SizedBox(height: 6),
        Prose(
          _won
              ? '티켓북에 넣어 두었어요.'
              : '예매 이틀 뒤, 입금하지 않은 표가 취소되면서 다시 풀리곤 해요. '
                  '시각은 예매처마다 달라요.',
          textAlign: TextAlign.center,
          style: AppText.body.copyWith(color: colors.textDim),
        ),
        const SizedBox(height: 22),
        if (_won)
          close
        else if (row)
          Row(
            spacing: 10,
            children: [
              Expanded(flex: 3, child: again),
              Expanded(flex: 2, child: close),
            ],
          )
        else ...[again, const SizedBox(height: 10), close],
      ],
    );
  }
}
