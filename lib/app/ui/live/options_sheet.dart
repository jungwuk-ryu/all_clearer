import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/settings.dart';
import '../../live/live_session.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../editor/ticket_editor.dart';
import '../format.dart';
import '../settings/signal_rows.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';

/// 라이브 화면의 더 보기.
class OptionsSheet extends StatelessWidget {
  const OptionsSheet({super.key, required this.session, this.onGone});

  final LiveSession session;

  /// 티켓을 지운 뒤 화면을 닫습니다.
  final VoidCallback? onGone;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final colors = AppColors.of(context);
          final services = session.services;
          final settings = services.store.settings;
          final saved = services.store.ticket(session.ticket.id) != null;
          Icon icon(IconData data) =>
              Icon(data, size: 20, color: colors.textDim);
          return SheetScaffold(
            title: '라이브 설정',
            children: [
              Segmented<Readout>(
                value: settings.readout,
                items: const {
                  Readout.remaining: '남은 시간 크게',
                  Readout.clock: '서버 시각 크게',
                },
                onChanged: (v) =>
                    services.store.settings = settings.copyWith(readout: v),
              ),
              const SizedBox(height: 16),
              SignalRows(services: services),
              if (services.pip.isSupported && !kIsWeb) ...[
                const SizedBox(height: 12),
                AutoPipRow(settings: settings, onChanged: (v) {
                  services.store.settings = settings.copyWith(autoPip: v);
                }),
              ],
              const SizedBox(height: 12),
              RowGroup(
                indent: 52,
                children: [
                  ListRow(
                    leading: icon(AppIcons.pencil),
                    title: saved ? '티켓 고치기' : '티켓으로 만들기',
                    onTap: () async {
                      final next = saved
                          ? await TicketEditor.open(context,
                              ticket: session.ticket)
                          : await TicketEditor.open(context,
                              source: session.ticket.source);
                      if (next != null) session.edit(next);
                    },
                  ),
                  ListRow(
                    leading: icon(AppIcons.share),
                    title: '함께 갈 사람에게 보내기',
                    subtitle: '받은 사람이 앱에 붙여넣으면 같은 티켓이 돼요',
                    onTap: () => SharePlus.instance
                        .share(ShareParams(text: shareText(session.ticket))),
                  ),
                  if (saved)
                    ListRow(
                      leading:
                          Icon(AppIcons.trash, size: 20, color: colors.danger),
                      title: '티켓 지우기',
                      titleColor: colors.danger,
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        final yes = await confirm(
                          context,
                          title: '티켓을 지울까요?',
                          message:
                              '${session.ticket.displayTitle} 티켓과 알림이 사라져요.',
                          action: '지우기',
                        );
                        if (!yes) return;
                        navigator.pop();
                        onGone?.call();
                        services.store.removeTicket(session.ticket.id);
                      },
                    ),
                ],
              ),
            ],
          );
        },
      );
}

class AutoPipRow extends StatelessWidget {
  const AutoPipRow(
      {super.key, required this.settings, required this.onChanged});

  final Settings settings;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => RowGroup(
        children: [
          ListRow(
            title: '앱을 벗어나면 작은 창으로',
            subtitle: '예매 페이지 위에 카운트다운이 떠 있어요',
            trailing: AppSwitch(
              label: '앱을 벗어나면 작은 창으로',
              value: settings.autoPip,
              onChanged: onChanged,
            ),
          ),
        ],
      );
}
