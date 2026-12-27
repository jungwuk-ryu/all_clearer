import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/time/time_source.dart';
import '../../core/timing/countdown_text.dart';
import '../../core/timing/golden_timing.dart';
import '../../core/timing/kst.dart';
import '../../core/timing/opening.dart';
import '../../data/sites.dart';
import '../../data/ticket.dart';
import '../../live/live_session.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/layout.dart';
import '../design/tokens.dart';
import '../editor/site_picker.dart';
import '../editor/ticket_editor.dart';
import '../format.dart';
import '../live/live_screen.dart';
import '../live/live_view.dart';
import '../live/result_scene.dart';
import '../page_frame.dart';
import '../settings/settings_screen.dart';
import '../widgets/buttons.dart';
import '../widgets/digits.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';
import 'hero_ticket.dart';
import 'ticket_row.dart';
import '../widgets/prose.dart';

/// 예매처 시계만 볼 때 쓰는, 저장하지 않는 티켓.
Ticket quickTicket(TimeSource source) => Ticket(
      id: 'quick',
      title: '',
      source: source,
      opening: RepeatOpening.onTheHour,
      style: (source is SiteSource ? siteForHost(source.host)?.style : null) ??
          OpenStyle.reload,
      reminders: const {},
    );

/// 첫 화면. 다음 오픈이 무엇인지부터 보여줍니다.
class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  /// 넓은 화면에서 오른쪽에 펼친 티켓.
  String? _selected;

  late final AppServices _services = AppScope.of(context);
  late final _standard = _services.clocks.stateOf(const StandardSource());
  late final _changes = Listenable.merge([_services.store, _standard]);

  late final AppLifecycleListener _lifecycle;
  Timer? _turn;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void dispose() {
    _turn?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// 켜 둔 채로 자정이 지나면 "내일"이 "오늘"이 되고, 열린 지 10분이 지나면 결과를
  /// 묻습니다. 그 순간에 맞춰 다시 그립니다.
  void _awaitTurn(int nowUs) {
    final today = instantOf(nowUs).inKst;
    var next = kst(today.year, today.month, today.day + 1).epochUs;
    for (final ticket in _services.store.tickets) {
      if (ticket.opening case final OnceOpening o) {
        final asks = o.atUs + o.graceUs + 1;
        if (asks > nowUs) next = math.min(next, asks);
      }
    }
    _turn?.cancel();
    _turn = Timer(Duration(microseconds: next - nowUs + 1000), _refresh);
  }

  void _open(Ticket ticket) {
    if (AppLayout.of(context).twoPane && ticket.id != 'quick') {
      setState(() => _selected = ticket.id);
      return;
    }
    LiveScreen.open(context, ticket);
  }

  Future<void> _clock(TimeSource source) async {
    if (source is SiteSource) _services.store.touchSite(source);
    await LiveScreen.open(context, quickTicket(source));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _changes,
        builder: (context, _) {
          final layout = AppLayout.of(context);
          final now = _services.nowUs();
          _awaitTurn(now);
          final groups = TicketGroups.of(_services.store.tickets, nowUs: now);
          final shown =
              groups.all.where((t) => t.id == _selected).firstOrNull ??
                  groups.upcoming.firstOrNull;
          final spread = layout.isBook && groups.all.isEmpty;
          final list = PageFrame(
            title: '올클러',
            trailing: const _HeaderTools(),
            maxWidth: spread ? double.infinity : PageFrame.tab,
            children: spread
                ? [
                    FoldSpread(
                      left: _empty(),
                      right: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: _clocks(),
                      ),
                    ),
                  ]
                : _sections(context, groups, two: layout.twoPane),
          );
          if (!layout.twoPane || shown == null) return list;
          final padding = MediaQuery.paddingOf(context);
          // 반쯤 접힌 화면에서는 접힌 자리를 두 칸의 경계로 씁니다.
          final fold = layout.isBook ? layout.fold : null;
          return Row(
            children: [
              SizedBox(
                width: fold?.left ??
                    (layout.size.width * .42).clamp(360.0, 460.0) +
                        padding.left,
                child: MediaQuery.removePadding(
                    context: context, removeRight: true, child: list),
              ),
              if (fold != null) SizedBox(width: fold.width),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      0, padding.top + 12, padding.right + 14, 14),
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(34),
                    child: LivePane(key: ValueKey(shown.id), ticket: shown),
                  ),
                ),
              ),
            ],
          );
        },
      );

  List<Widget> _sections(BuildContext context, TicketGroups groups,
      {required bool two}) {
    final hero = two ? null : groups.upcoming.firstOrNull;
    final rest = two ? groups.upcoming : groups.upcoming.skip(1).toList();
    return [
      for (final ticket in groups.waiting.take(3)) ...[
        _AskCard(ticket: ticket),
        const SizedBox(height: 12),
      ],
      if (hero != null)
        HeroTicket(
          key: ValueKey(hero.id),
          ticket: hero,
          onTap: () => _open(hero),
          onLongPress: () => showTicketMenu(context, hero),
        )
      else if (groups.upcoming.isEmpty)
        _empty(),
      if (rest.isNotEmpty) ...[
        if (!two) ...[
          const SizedBox(height: 28),
          const SectionTitle('다가오는 티켓'),
        ],
        for (final ticket in rest) ...[
          TicketRow(
            ticket: ticket,
            selected: two &&
                ticket.id == (_selected ?? groups.upcoming.first.id),
            onTap: () => _open(ticket),
            onLongPress: () => showTicketMenu(context, ticket),
          ),
          const SizedBox(height: 10),
        ],
      ],
      const SizedBox(height: 22),
      ..._clocks(),
      if (kIsWeb) ...[const SizedBox(height: 30), const _AppBanner()],
    ];
  }

  Widget _empty() =>
      EmptyTicket(onPaste: () => _create(paste: true), onNew: _create);

  List<Widget> _clocks() {
    final store = _services.store;
    return [
      const SectionTitle('서버 시계'),
      const SizedBox(height: 4),
      LayoutBuilder(builder: (context, box) {
        final columns = (box.maxWidth / 86).floor().clamp(3, 10);
        final sources = <TimeSource>{
          ...store.recentSites.take(columns),
          for (final s in sites)
            if (s.featured) s.source,
          const StandardSource(),
        };
        return SiteGrid(
          sources: sources.take(columns * 2 - 1).toList(),
          onTap: _clock,
          onLongPress: store.forgetSite,
          trailing: AddTile(
            text: '더 찾기',
            onTap: () async {
              final source = await SitePicker.open(context, clocksToo: true);
              if (source != null) await _clock(source);
            },
          ),
        );
      }),
    ];
  }

  Future<void> _create({bool paste = false}) async {
    final saved = await TicketEditor.open(context, pasteNow: paste);
    if (saved != null && mounted) setState(() => _selected = saved.id);
  }
}

/// 티켓을 지금 필요한 순서로 나눕니다.
class TicketGroups {
  const TicketGroups._(this.upcoming, this.waiting);

  /// 앞으로 열릴 티켓. 가까운 것이 앞입니다.
  final List<Ticket> upcoming;

  /// 열린 지 오래됐는데 결과를 알려주지 않은 티켓.
  final List<Ticket> waiting;

  List<Ticket> get all => [...upcoming, ...waiting];

  static TicketGroups of(List<Ticket> tickets, {required int nowUs}) {
    final upcoming = <(int, Ticket)>[];
    final waiting = <Ticket>[];
    for (final ticket in tickets) {
      final next = ticket.opening.currentUs(nowUs);
      if (next == null) {
        waiting.add(ticket);
      } else {
        upcoming.add((next, ticket));
      }
    }
    // 되풀이되는 시계가 진짜 오픈을 밀어내지 않도록 뒤에 둡니다.
    upcoming.sort((a, b) {
      final repeats = (a.$2.opening.repeats ? 1 : 0)
          .compareTo(b.$2.opening.repeats ? 1 : 0);
      return repeats != 0 ? repeats : a.$1.compareTo(b.$1);
    });
    return TicketGroups._([for (final u in upcoming) u.$2], waiting);
  }
}

class _HeaderTools extends StatelessWidget {
  const _HeaderTools();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final services = AppScope.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: '표준시',
          child: TickingText(
            () => serverClockText(services.nowUs() + 33000, tenths: false),
            style: AppText.digits(16,
                weight: 600, width: 92, color: colors.textDim),
          ),
        ),
        const SizedBox(width: 4),
        PlainIconButton(AppIcons.gear,
            label: '설정', onTap: () => SettingsScreen.open(context)),
      ],
    );
  }
}

/// 결과를 묻는 작은 카드.
class _AskCard extends StatelessWidget {
  const _AskCard({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    void finish(StubResult result) => finishTicket(context, ticket,
        openedAtUs: ticket.opening.nextUs(0) ?? 0, result: result);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TitleText(ticket.displayTitle,
              style: AppText.heading.copyWith(color: colors.text)),
          Text('어떻게 됐어요?',
              style: AppText.body.copyWith(color: colors.textDim)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton('잡았어요',
                    compact: true, onTap: () => finish(StubResult.success)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton('놓쳤어요',
                    compact: true,
                    kind: ButtonKind.neutral,
                    onTap: () => finish(StubResult.miss)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 티켓이 하나도 없을 때. 그래도 정확한 시각은 살아 있습니다.
class EmptyTicket extends StatelessWidget {
  const EmptyTicket({super.key, required this.onPaste, required this.onNew});

  final VoidCallback onPaste;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    const colors = AppColors.dark;
    final services = AppScope.of(context);
    return Column(
      children: [
        AppColorsScope(
          colors: colors,
          child: TicketStage(
            clock: () => services.clocks.stateOf(const StandardSource()).clock,
            energy: .46,
            center: FittedBox(
              child: TickingText(
                () => serverClockText(services.nowUs() + 33000),
                semantics: '한국 표준시',
                style: AppText.digits(84,
                    weight: 620, width: 74, color: colors.text),
              ),
            ),
            // 아래 숫자가 같은 이름으로 읽힙니다.
            header: ExcludeSemantics(
              child: Text('한국 표준시',
                  style: AppText.label.copyWith(color: colors.textDim)),
            ),
            footer: Row(
              children: [
                Expanded(
                  child: TitleText('어떤 표를\n잡으러 가세요?',
                      style: AppText.heading.copyWith(color: colors.text)),
                ),
                const SizedBox(width: 10),
                AppButton('공지 붙여넣기',
                    kind: ButtonKind.bright,
                    compact: true,
                    expand: false,
                    onTap: onPaste),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        AppButton('직접 만들기',
            kind: ButtonKind.neutral, icon: AppIcons.plus, onTap: onNew),
      ],
    );
  }
}

/// 넓은 화면의 오른쪽 칸에 펼친 라이브 화면.
class LivePane extends StatefulWidget {
  const LivePane({super.key, required this.ticket});

  final Ticket ticket;

  @override
  State<LivePane> createState() => _LivePaneState();
}

class _LivePaneState extends State<LivePane> {
  late final LiveSession _session =
      LiveSession(AppScope.of(context), widget.ticket, embedded: true);

  @override
  void initState() {
    super.initState();
    _session.hold();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _session.start();
  }

  @override
  void dispose() {
    _session.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LiveView(
        session: _session,
        onExpand: () => LiveScreen.expand(context, _session),
      );
}

/// 길게 눌렀을 때.
Future<void> showTicketMenu(BuildContext page, Ticket ticket) {
  final services = AppScope.of(page);
  return showAppSheet<void>(
    page,
    builder: (context) {
      final colors = AppColors.of(context);
      final navigator = Navigator.of(context);
      final when = openingText(ticket.opening, nowUs: services.nowUs());
      return SheetScaffold(
        title: ticket.displayTitle,
        children: [
          Prose(
            ticket.title.isEmpty ? when : '${ticket.placeName} · $when',
            style: AppText.body.copyWith(color: colors.textDim),
          ),
          const SizedBox(height: 16),
          RowGroup(
            indent: 52,
            children: [
              ListRow(
                leading:
                    Icon(AppIcons.pencil, size: 20, color: colors.textDim),
                title: '고치기',
                // 메뉴를 먼저 닫습니다. 고치는 동안 알림을 눌러 카운트다운이 열리면,
                // 나중에 닫으려다 엉뚱한 화면을 닫게 됩니다.
                onTap: () {
                  navigator.pop();
                  unawaited(TicketEditor.open(page, ticket: ticket));
                },
              ),
              ListRow(
                leading:
                    Icon(AppIcons.trash, size: 20, color: colors.danger),
                title: '지우기',
                titleColor: colors.danger,
                onTap: () async {
                  final yes = await confirm(
                    context,
                    title: '티켓을 지울까요?',
                    message: '${ticket.displayTitle} 티켓과 알림이 사라져요.',
                    action: '지우기',
                  );
                  if (!yes) return;
                  services.store.removeTicket(ticket.id);
                  navigator.pop();
                },
              ),
            ],
          ),
        ],
      );
    },
  );
}

/// 웹에서만 보이는 앱 안내.
class _AppBanner extends StatelessWidget {
  const _AppBanner();

  static final _ios = Uri.parse('https://apps.apple.com/kr/app/id6711347479');
  static final _android = Uri.parse(
      'https://play.google.com/store/apps/details?id=com.jungwuk.allclearer');

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('앱에서는 더 정확해요',
              style: AppText.heading.copyWith(color: colors.text)),
          const SizedBox(height: 2),
          Prose('예매처 서버에 직접 물어보고, 진동과 알림까지 쓸 수 있어요.',
              style: AppText.body.copyWith(color: colors.textDim)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton('App Store',
                    compact: true, onTap: () => launchUrl(_ios)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton('Google Play',
                    compact: true, onTap: () => launchUrl(_android)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
