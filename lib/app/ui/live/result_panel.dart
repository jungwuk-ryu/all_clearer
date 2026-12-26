import 'package:flutter/widgets.dart';

import '../../data/ticket.dart';
import '../../live/live_session.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../widgets/buttons.dart';
import 'result_scene.dart';
import '../widgets/prose.dart';

/// 열린 뒤에 결과를 묻습니다.
class ResultPanel extends StatelessWidget {
  const ResultPanel({super.key, required this.session, this.compact = false});

  final LiveSession session;

  /// 두 버튼을 나란히 놓습니다. 높이가 [height]보다 낮은 자리에서 씁니다.
  final bool compact;

  static const height = 244.0;

  void _finish(BuildContext context, StubResult result) =>
      finishTicket(context, session.ticket,
          openedAtUs: session.openUs, result: result, replace: true);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final caught = AppButton('잡았어요',
        icon: AppIcons.confetti,
        kind: ButtonKind.bright,
        onTap: () => _finish(context, StubResult.success));
    final missed = AppButton('놓쳤어요',
        kind: ButtonKind.neutral,
        onTap: () => _finish(context, StubResult.miss));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('어떻게 됐어요?',
            style: AppText.title.copyWith(color: colors.text)),
        const SizedBox(height: 4),
        Prose('천천히 답해도 돼요. 표부터 잡으세요.',
            style: AppText.body.copyWith(color: colors.textDim)),
        const SizedBox(height: 18),
        if (compact)
          Row(
            spacing: 10,
            children: [Expanded(child: caught), Expanded(child: missed)],
          )
        else ...[
          caught,
          const SizedBox(height: 10),
          missed,
        ],
        if (session.ticket.link != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: PlainTextButton('예매 페이지 다시 열기',
                onTap: () => openTicketLink(context, session.ticket)),
          ),
      ],
    );
  }
}
