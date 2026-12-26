import 'package:flutter/widgets.dart';

import '../../core/timing/kst.dart';
import '../../core/timing/opening.dart';
import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/tokens.dart';
import '../format.dart';
import '../widgets/pressable.dart';
import '../widgets/site_mark.dart';
import '../widgets/ticket_shape.dart';

/// 목록 속의 작은 티켓.
class TicketRow extends StatelessWidget {
  const TicketRow({
    super.key,
    required this.ticket,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
  });

  final Ticket ticket;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;

  static const _stub = 78.0;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final now = AppScope.of(context).nowUs();
    final (big, small) = _when(now);
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      selected: selected,
      scale: .98,
      child: Container(
        constraints: const BoxConstraints(minHeight: 78),
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: colors.surface,
          shape: TicketBorder(
            cut: _stub,
            radius: 22,
            notch: 7,
            axis: Axis.vertical,
            side: selected
                ? BorderSide(color: colors.accent, width: 2)
                : BorderSide.none,
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              SizedBox(
                width: _stub - 1,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FittedBox(
                      child: Text(big,
                          style: AppText.digits(21,
                              weight: 700, width: 94, color: colors.text)),
                    ),
                    Text(small,
                        style:
                            AppText.tiny.copyWith(color: colors.textDim)),
                  ],
                ),
              ),
              Perforation(
                  color: colors.isDark
                      ? const Color(0x2EFFFFFF)
                      : const Color(0x261B2340),
                  axis: Axis.vertical,
                  inset: 12),
              const SizedBox(width: 15),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ticket.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            AppText.bodyStrong.copyWith(color: colors.text),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        ticket.title.isEmpty
                            ? openingText(ticket.opening, nowUs: now)
                            : ticket.placeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            AppText.caption.copyWith(color: colors.textDim),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SiteMark(ticket.source, size: 34),
              const SizedBox(width: 16),
            ],
          ),
        ),
      ),
    );
  }

  /// 왼쪽 반쪽에 적을 말. 가까우면 시각을, 멀면 날짜를 크게 적습니다.
  (String, String) _when(int nowUs) {
    switch (ticket.opening) {
      case final RepeatOpening r:
        return switch (r.unit) {
          RepeatUnit.minute => (':${two(r.second)}', '매분'),
          RepeatUnit.hour => (':${two(r.second ~/ 60)}', '매시'),
          RepeatUnit.day => (
              '${two(r.second ~/ 3600)}:${two(r.second % 3600 ~/ 60)}',
              '매일'
            ),
        };
      case final OnceOpening o:
        final at = instantOf(o.atUs);
        final t = at.inKst;
        final days = daysBetween(instantOf(nowUs), at);
        if (days < 0) return ('${t.month}/${t.day}', '지났어요');
        if (days <= 1) return (clockLabel(at), days == 0 ? '오늘' : '내일');
        return (
          '${t.month}/${t.day}',
          '${weekdayNames[t.weekday - 1]} ${clockLabel(at)}'
        );
    }
  }
}
