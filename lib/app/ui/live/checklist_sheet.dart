import 'package:flutter/widgets.dart';

import '../../data/ticket.dart';
import '../../live/live_session.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import '../widgets/surfaces.dart';
import '../widgets/prose.dart';

/// 오픈 전에 끝내 둘 일.
class ChecklistSheet extends StatelessWidget {
  const ChecklistSheet({super.key, required this.session});

  final LiveSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final ticket = session.ticket;
          final all = ticket.doneCount == ticket.checklist.length;
          return SheetScaffold(
            title: '오픈 준비',
            children: [
              Prose(
                all
                    ? '준비가 끝났어요. 이제 박자만 타면 돼요.'
                    : '승부는 보통 여기서 갈려요. 오픈 전에 하나씩 확인해 두세요.',
                style: AppText.body
                    .copyWith(color: AppColors.of(context).textDim),
              ),
              const SizedBox(height: 16),
              ChecklistRows(ticket: ticket, onChanged: session.edit),
            ],
          );
        },
      );
}

class ChecklistRows extends StatelessWidget {
  const ChecklistRows(
      {super.key, required this.ticket, required this.onChanged});

  final Ticket ticket;
  final ValueChanged<Ticket> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return RowGroup(
      indent: 52,
      children: [
        for (final item in ticket.checklist)
          Pressable(
            haptic: true,
            scale: .985,
            selected: ticket.done.contains(item),
            onTap: () => onChanged(ticket.copyWith(
              done: ticket.done.contains(item)
                  ? ({...ticket.done}..remove(item))
                  : {...ticket.done, item},
            )),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              child: Row(
                children: [
                  Icon(
                    ticket.done.contains(item)
                        ? AppIcons.checkCircleFill
                        : AppIcons.circle,
                    size: 23,
                    color: ticket.done.contains(item)
                        ? colors.ready
                        : colors.textFaint,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Prose(
                      item,
                      style: AppText.bodyStrong.copyWith(
                        color: ticket.done.contains(item)
                            ? colors.textFaint
                            : colors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
