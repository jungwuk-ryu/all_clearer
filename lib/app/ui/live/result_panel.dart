import 'dart:math' as math;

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
  const ResultPanel({super.key, required this.session, required this.room});

  final LiveSession session;

  /// 쓸 수 있는 높이. 모자라면 두 버튼을 나란히 놓습니다.
  final double room;

  static const _calm = '천천히 답해도 돼요. 표부터 잡으세요.';

  /// 두 버튼을 위아래로 놓을 때의 높이. [text]는 기기에서 키운 글자의 배율입니다.
  static double heightFor(double text) => 173 + 71 * text;

  void _finish(BuildContext context, StubResult result) =>
      finishTicket(context, session.ticket,
          openedAtUs: session.openUs, result: result, replace: true);

  @override
  Widget build(BuildContext context) {
    final compact =
        room < heightFor(MediaQuery.textScalerOf(context).scale(1));
    return MediaQuery.withClampedTextScaling(
      // 나란히 놓아도 모자란 아주 낮은 창에서는 버튼이 가려지지 않을 만큼만 글자를
      // 키웁니다.
      maxScaleFactor:
          compact ? math.max(1, (room - 108) / 71) : double.infinity,
      child: Builder(builder: (context) => _content(context, compact)),
    );
  }

  Widget _content(BuildContext context, bool compact) {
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
        if (compact)
          OneLine(_calm, style: AppText.body.copyWith(color: colors.textDim))
        else
          Prose(_calm,
              textAlign: TextAlign.center,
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
