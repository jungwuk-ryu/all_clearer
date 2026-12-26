import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'design/layout.dart';
import 'design/tokens.dart';
import 'widgets/prose.dart';

/// 탭 화면의 공통 뼈대: 큰 제목과 스크롤되는 내용.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.trailing,
    this.maxWidth = 760,
    this.controller,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  /// 넓은 화면에서 줄이 너무 길어지지 않게 합니다.
  final double maxWidth;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(builder: (context, box) {
      final side = math.max(Gap.page, (box.maxWidth - maxWidth) / 2);
      return ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(
          math.max(side, padding.left + Gap.page),
          padding.top + (AppLayout.of(context).isShort ? 8 : 14),
          math.max(side, padding.right + Gap.page),
          padding.bottom + 28,
        ),
        children: [
          SizedBox(
            height: 46 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.6),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.display.copyWith(color: colors.text)),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Prose(subtitle!,
                style: AppText.body.copyWith(color: colors.textDim)),
          ],
          const SizedBox(height: 18),
          ...children,
        ],
      );
    });
  }
}
