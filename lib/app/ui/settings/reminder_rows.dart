import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../services/reminders.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/prose.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';
import '../widgets/toast.dart';

/// `30분 전, 10분 전`.
String remindersText(Set<int> reminders) => reminders.isEmpty
    ? '받지 않음'
    : ([...reminders]..sort((a, b) => b.compareTo(a)))
        .map((m) => '${reminderLabel(m)} 전')
        .join(', ');

/// 알림을 쓰는 티켓을 저장한 뒤에 부릅니다. 허락을 구하고, 알림이 오지 않거나 늦을
/// 기기라면 그렇다고 알립니다.
Future<void> askForReminders(
    BuildContext context, AppServices services) async {
  final reminders = services.reminders;
  final store = services.store;
  final access = await reminders.request();
  if (access == ReminderAccess.off && context.mounted) {
    showToast(context, '기기에서 알림이 꺼져 있어요. 올클러 설정에서 켤 수 있어요.',
        icon: AppIcons.warningCircleFill,
        duration: const Duration(milliseconds: 4200));
  }
  if (access == ReminderAccess.delayed &&
      !store.settings.exactAsked &&
      context.mounted) {
    store.settings = store.settings.copyWith(exactAsked: true);
    final go = await confirm(
      context,
      title: '제시간에 알려드릴까요?',
      message: '안드로이드는 배터리를 아끼려고 알림을 몇 분 늦게 보내기도 해요. '
          '다음 화면에서 허용해 주시면 정확한 시각에 알려드려요.',
      action: '허용하러 가기',
      cancel: '괜찮아요',
      kind: ButtonKind.primary,
    );
    if (go) await reminders.requestExact();
  }
  reminders.sync(store.tickets);
}

/// 설정 화면의 알림 칸. 기기에서 막혀 있으면 푸는 길까지 안내합니다.
class ReminderRows extends StatefulWidget {
  const ReminderRows({super.key, required this.services});

  final AppServices services;

  @override
  State<ReminderRows> createState() => _ReminderRowsState();
}

class _ReminderRowsState extends State<ReminderRows> {
  late final AppLifecycleListener _lifecycle;
  ReminderAccess _access = ReminderAccess.ready;

  Reminders get _reminders => widget.services.reminders;

  @override
  void initState() {
    super.initState();
    // 기기 설정에 다녀오면 다시 봅니다.
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final access = await _reminders.check();
    if (!mounted || access == _access) return;
    setState(() => _access = access);
    _reminders.sync(widget.services.store.tickets);
  }

  Future<void> _allow() async {
    // 한 번 거절하면 기기가 더는 묻지 않으므로 설정으로 보냅니다.
    if (await _reminders.request() == ReminderAccess.off) {
      await _reminders.openSettings();
    }
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final store = widget.services.store;
    Widget warning() => Icon(AppIcons.warningCircleFill,
        size: 20, color: colors.warn);
    return RowGroup(
      children: [
        switch (_access) {
          ReminderAccess.ready => null,
          ReminderAccess.off => ListRow(
              leading: warning(),
              title: '알림 켜기',
              subtitle: '지금은 기기에서 꺼져 있어서 알려드릴 수 없어요',
              showCaret: true,
              onTap: _allow,
            ),
          ReminderAccess.delayed => ListRow(
              leading: warning(),
              title: '제시간에 알리기',
              subtitle: '지금은 몇 분 늦을 수 있어요. 눌러서 허용해 주세요',
              showCaret: true,
              onTap: () async {
                await _reminders.requestExact();
                await _check();
              },
            ),
        },
        ListRow(
          title: '새 티켓의 기본 알림',
          subtitle: remindersText(store.settings.reminders),
          showCaret: true,
          onTap: () => showAppSheet<void>(
            context,
            builder: (_) => ReminderSheet(
              value: store.settings.reminders,
              onChanged: (v) =>
                  store.settings = store.settings.copyWith(reminders: v),
            ),
          ),
        ),
      ].nonNulls.toList(),
    );
  }
}

/// 몇 분 전에 알릴지 고릅니다.
class ReminderSheet extends StatefulWidget {
  const ReminderSheet(
      {super.key, required this.value, required this.onChanged});

  final Set<int> value;
  final ValueChanged<Set<int>> onChanged;

  @override
  State<ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<ReminderSheet> {
  late Set<int> _value = widget.value;

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: '알림',
        children: [
          Prose(
            '여러 개를 골라도 돼요. 알림을 누르면 바로 라이브 화면이 열려요.',
            style: AppText.body.copyWith(color: AppColors.of(context).textDim),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final minutes in const [3, 5, 10, 30, 60, 1440])
                ChoicePill(
                  '${reminderLabel(minutes)} 전',
                  selected: _value.contains(minutes),
                  onTap: () {
                    setState(() => _value = _value.contains(minutes)
                        ? ({..._value}..remove(minutes))
                        : {..._value, minutes});
                    widget.onChanged(_value);
                  },
                ),
            ],
          ),
        ],
      );
}
