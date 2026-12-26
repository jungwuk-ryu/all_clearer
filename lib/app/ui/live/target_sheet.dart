import 'package:flutter/widgets.dart';

import '../../core/timing/kst.dart';
import '../../core/timing/opening.dart';
import '../../live/live_session.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../editor/ticket_editor.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';

/// 되풀이되는 시계의 목표를 짧게. `정각`, `30분`, `0초`, `10:00`.
String targetShort(RepeatOpening opening) => switch (opening.unit) {
      RepeatUnit.minute => '${opening.second}초',
      RepeatUnit.hour when opening.second == 0 => '정각',
      RepeatUnit.hour => '${opening.second ~/ 60}분',
      RepeatUnit.day => '${two(opening.second ~/ 3600)}:'
          '${two(opening.second % 3600 ~/ 60)}',
    };

/// 예매처 시계로 무엇을 기다릴지 고릅니다.
class TargetSheet extends StatelessWidget {
  const TargetSheet({super.key, required this.session});

  final LiveSession session;

  static const _choices = [
    (RepeatOpening(RepeatUnit.hour), '다음 정각까지'),
    (RepeatOpening(RepeatUnit.hour, 1800), '다음 30분까지'),
    (RepeatOpening(RepeatUnit.minute), '박자를 익혀 보기 좋아요'),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final colors = AppColors.of(context);
          final current = session.ticket.opening;
          return SheetScaffold(
            title: '무엇을 기다릴까요?',
            children: [
              RowGroup(
                children: [
                  for (final (opening, hint) in _choices)
                    ListRow(
                      title: opening.label,
                      subtitle: hint,
                      trailing: current == opening
                          ? Icon(AppIcons.check, size: 20, color: colors.accent)
                          : null,
                      onTap: () {
                        session.edit(session.ticket.copyWith(opening: opening));
                        Navigator.pop(context);
                      },
                    ),
                  ListRow(
                    title: '날짜와 시각 정하기',
                    subtitle: '티켓으로 만들어 두고 알림도 받아요',
                    showCaret: true,
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      final saved = await TicketEditor.open(context,
                          source: session.ticket.source);
                      if (saved == null) return;
                      session.edit(saved);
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
