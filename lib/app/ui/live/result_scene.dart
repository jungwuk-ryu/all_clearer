import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/cue/cue_plan.dart';
import '../../core/timing/kst.dart';
import '../../core/timing/opening.dart';
import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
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
  bool replace = false,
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
  if (replace) {
    await navigator.pushReplacement(route);
  } else {
    await navigator.push(route);
  }
}

Future<void> openTicketLink(BuildContext context, Ticket ticket) async {
  final link = ticket.link;
  if (link == null) return;
  final opened = await launchUrl(link, mode: LaunchMode.externalApplication)
      .catchError((Object _) => false);
  if (!opened && context.mounted) {
    showToast(context, '페이지를 열지 못했어요. 주소를 확인해 주세요.',
        icon: AppIcons.warningCircleFill);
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
    final morning = ticket.site?.matchesHost('interpark.com') ?? false;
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
  Widget build(BuildContext context) => AppColorsScope(
        colors: AppColors.dark,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Horizon(
            state: _horizon,
            line: .58,
            child: SafeArea(
              child: LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth > box.maxHeight;
                final width = wide
                    ? (box.maxHeight * .58).clamp(150.0, 300.0)
                    : (box.maxHeight * .34).clamp(170.0, 300.0);
                final card = AnimatedBuilder(
                  animation: _show,
                  builder: (context, _) {
                    final t = _show.value;
                    final enter =
                        Curves.easeOutBack.transform(_part(t, 0, .26));
                    return Opacity(
                      opacity: _part(t, 0, .10),
                      child: Transform.translate(
                        offset: Offset(0, 60 * (1 - enter)),
                        child: Transform.scale(
                          scale: .86 + .14 * enter,
                          child: StubCard(
                            stub: widget.stub,
                            width: width,
                            stamp: Curves.easeIn
                                .transform(_part(t, .32, .40)),
                            tear: Curves.easeOutBack
                                .transform(_part(t, .62, .82)),
                          ),
                        ),
                      ),
                    );
                  },
                );
                final words = FadeTransition(
                  opacity: CurvedAnimation(
                      parent: _show, curve: const Interval(.76, 1)),
                  child: _words(context),
                );
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                        minHeight: box.maxHeight, minWidth: box.maxWidth),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: wide
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                card,
                                const SizedBox(width: 56),
                                SizedBox(width: 340, child: words),
                              ],
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                card,
                                const SizedBox(height: 48),
                                ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 420),
                                    child: words),
                              ],
                            ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      );

  Widget _words(BuildContext context) {
    final colors = AppColors.of(context);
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
        if (!_won) ...[
          AppButton('취소표에 다시 도전',
              icon: AppIcons.refresh, kind: ButtonKind.bright, onTap: _again),
          const SizedBox(height: 10),
        ],
        AppButton(
          '닫기',
          kind: _won ? ButtonKind.bright : ButtonKind.neutral,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
