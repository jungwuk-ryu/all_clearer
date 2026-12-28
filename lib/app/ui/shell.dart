import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../services/services.dart';
import 'book/book_view.dart';
import 'design/app_icons.dart';
import 'design/glass.dart';
import 'design/layout.dart';
import 'design/system_bars.dart';
import 'design/tokens.dart';
import 'editor/ticket_editor.dart';
import 'home/home_view.dart';
import 'live/live_screen.dart';
import 'practice/practice_view.dart';
import 'widgets/pressable.dart';

enum _Tab {
  tickets('티켓', AppIcons.ticket, AppIcons.ticketFill),
  practice('연습', AppIcons.metronome, AppIcons.metronomeFill),
  book('티켓북', AppIcons.book, AppIcons.bookFill);

  const _Tab(this.label, this.icon, this.active);

  final String label;
  final IconData icon;
  final IconData active;
}

/// 탭 셋과 떠 있는 유리 막대.
///
/// 막대는 창의 모양에 따라 아래, 왼쪽, 오른쪽으로 옮겨 다닙니다. 내용은 막대 밑을
/// 지나가고, 끝까지 밀면 막대를 비켜납니다.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  _Tab _tab = _Tab.tickets;
  late final AppServices _services = AppScope.of(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _services.reminders.opened.addListener(_fromReminder);
      _services.inbox.text.addListener(_fromInbox);
      _services.pip.active.addListener(_fromInbox);
      _fromReminder();
      _fromInbox();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 작은 창이 다 펼쳐졌을 수 있습니다.
    if (_services.inbox.text.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fromInbox());
    }
  }

  @override
  void dispose() {
    _services.reminders.opened.removeListener(_fromReminder);
    _services.inbox.text.removeListener(_fromInbox);
    _services.pip.active.removeListener(_fromInbox);
    super.dispose();
  }

  /// 알림을 눌러 들어오면 그 티켓의 라이브 화면을 바로 엽니다.
  void _fromReminder() {
    final id = _services.reminders.opened.value;
    if (id == null || !mounted) return;
    _services.reminders.opened.value = null;
    final ticket = _services.store.ticket(id);
    if (ticket == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    unawaited(LiveScreen.open(context, ticket));
  }

  /// 다른 앱에서 보내온 글로 티켓을 만듭니다. 보던 화면 위에 얹으므로, 카운트다운
  /// 중이었다면 저장한 뒤 그리로 돌아갑니다.
  void _fromInbox() {
    final AppServices(:inbox, :pip) = _services;
    final text = inbox.text.value;
    if (text == null || !mounted) return;
    // 작은 창으로 떠 있었다면 다 펼쳐진 다음에 엽니다.
    final isTiny = AppLayout.isTiny(MediaQuery.sizeOf(context));
    if (pip.showsApp && (pip.active.value || isTiny)) return;
    inbox.text.value = null;
    unawaited(_create(notice: text));
  }

  void _select(_Tab tab) {
    if (tab == _tab) return;
    HapticFeedback.selectionClick();
    setState(() => _tab = tab);
  }

  Future<void> _create({String? notice}) async {
    final saved = await TicketEditor.open(context, notice: notice);
    if (saved != null && mounted) setState(() => _tab = _Tab.tickets);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final layout = AppLayout.of(context);
    final media = MediaQuery.of(context);
    final side = layout.bar;
    final pad = media.padding;
    // 막대의 두께에 숨 쉴 틈을 더해 내용의 끝을 비웁니다.
    final inner = media.copyWith(
      padding: pad.copyWith(
        bottom: side == BarSide.bottom
            ? AppLayout.barGap(pad.bottom) + 90
            : pad.bottom,
        left: side == BarSide.leading ? pad.left + 84 : pad.left,
        right: side == BarSide.trailing
            ? AppLayout.barGap(pad.right) + 76
            : pad.right,
      ),
    );
    return SystemBars(
      over: colors.background,
      scrolls: true,
      child: ColoredBox(
        color: colors.background,
        child: Stack(
          children: [
            Positioned.fill(
              child: MediaQuery(
                data: inner,
                child: IndexedStack(
                  index: _tab.index,
                  children: [
                    for (final tab in _Tab.values)
                      TickerMode(
                        enabled: tab == _tab,
                        child: switch (tab) {
                          _Tab.tickets => const HomeView(),
                          _Tab.practice => const PracticeView(),
                          _Tab.book => const BookView(),
                        },
                      ),
                  ],
                ),
              ),
            ),
            _place(side, pad, _bar(side)),
          ],
        ),
      ),
    );
  }

  Widget _place(BarSide side, EdgeInsets pad, Widget bar) => switch (side) {
        BarSide.bottom => Positioned(
            left: 0,
            right: 0,
            bottom: AppLayout.barGap(pad.bottom),
            child: Center(child: bar),
          ),
        BarSide.leading => Positioned(
            left: pad.left + 14,
            top: pad.top,
            bottom: pad.bottom,
            child: Center(child: bar),
          ),
        BarSide.trailing => Positioned(
            right: AppLayout.barGap(pad.right),
            top: pad.top,
            bottom: pad.bottom,
            child: Center(child: bar),
          ),
      };

  Widget _bar(BarSide side) {
    final axis = side == BarSide.bottom ? Axis.horizontal : Axis.vertical;
    final add = _AddButton(onTap: _create);
    return FocusTraversalGroup(
      child: Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          TabCapsule(
            axis: axis,
            index: _tab.index,
            items: [
              for (final tab in _Tab.values)
                (label: tab.label, icon: tab.icon, active: tab.active),
            ],
            onSelect: (i) => _select(_Tab.values[i]),
          ),
          add,
        ],
      ),
    );
  }
}

typedef TabItem = ({String label, IconData icon, IconData active});

/// 유리 캡슐 속의 탭.
class TabCapsule extends StatelessWidget {
  const TabCapsule({
    super.key,
    required this.axis,
    required this.index,
    required this.items,
    required this.onSelect,
  });

  final Axis axis;
  final int index;
  final List<TabItem> items;
  final ValueChanged<int> onSelect;

  static const _width = 76.0;
  static const _height = 56.0;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // 유리 위의 글자는 뒤에 무엇이 비치든 읽혀야 하므로 흐린 색을 쓰지 않습니다.
    final idle = colors.text.withValues(alpha: .84);
    final horizontal = axis == Axis.horizontal;
    final w = horizontal ? _width : 62.0;
    final h = horizontal ? _height : 62.0;
    return Glass(
      radius: 34,
      padding: const EdgeInsets.all(5),
      child: SizedBox(
        width: horizontal ? w * items.length : w,
        height: horizontal ? h : h * items.length,
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: Motion.normal,
              curve: Motion.ease,
              left: horizontal ? w * index : 0,
              top: horizontal ? 0 : h * index,
              width: w,
              height: h,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.isDark
                      ? const Color(0x24FFFFFF)
                      : const Color(0x14121833),
                  shape: const RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.all(Radius.circular(29))),
                ),
              ),
            ),
            Flex(
              direction: axis,
              children: [
                for (final (i, item) in items.indexed)
                  Pressable(
                    onTap: () => onSelect(i),
                    label: item.label,
                    selected: i == index,
                    scale: .92,
                    child: SizedBox(
                      width: w,
                      height: h,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            i == index ? item.active : item.icon,
                            size: 23,
                            color: i == index ? colors.text : idle,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.label,
                            maxLines: 1,
                            textScaler: TextScaler.noScaling,
                            style: AppText.tiny.copyWith(
                              fontSize: 10.5,
                              color: i == index ? colors.text : idle,
                            ),
                          ),
                        ],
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

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        label: '새 티켓',
        scale: .9,
        child: Glass(
          child: SizedBox.square(
            dimension: 66,
            child: Icon(AppIcons.plus,
                size: 25, color: AppColors.of(context).text),
          ),
        ),
      );
}
