import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'design/layout.dart';
import 'design/tokens.dart';
import 'widgets/prose.dart';

/// 책처럼 반쯤 접은 화면에서 접힌 자리를 비우고 양쪽에 나눠 놓습니다.
///
/// 폭을 끝까지 쓰는 [PageFrame] 안에서만 씁니다.
class FoldSpread extends StatelessWidget {
  const FoldSpread({
    super.key,
    required this.left,
    required this.right,
    this.height,
  });

  final Widget left;
  final Widget right;

  /// 정하면 양쪽을 그 높이로 채우고, 비우면 내용만큼만 차지합니다.
  final double? height;

  static const _margin = 14.0;

  /// 왼쪽 면에 쓸 수 있는 폭과, 접힌 자리까지 비워 둘 폭.
  static ({double left, double gutter}) sizes(BuildContext context) {
    final fold = AppLayout.of(context).fold!;
    return (
      left: fold.left -
          MediaQuery.paddingOf(context).left -
          Gap.page -
          _margin,
      gutter: fold.width + _margin * 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sizes = FoldSpread.sizes(context);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: height == null
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: sizes.left, child: left),
          SizedBox(width: sizes.gutter),
          Expanded(child: right),
        ],
      ),
    );
  }
}

/// 탭 화면의 공통 뼈대: 큰 제목과 스크롤되는 내용.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.trailing,
    this.maxWidth = tab,
    this.controller,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  /// 넓은 화면에서 줄이 너무 길어지지 않게 합니다.
  final double maxWidth;

  /// 탭 셋이 함께 쓰는 폭. 같아야 탭을 옮겨도 제목이 옆으로 튀지 않습니다.
  static const tab = 700.0;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(builder: (context, box) {
      // 창 한가운데에 두되, 옆에 선 막대를 비켜납니다.
      final from = padding.left + Gap.page;
      final to = box.maxWidth - padding.right - Gap.page;
      final width = math.max(0.0, math.min(maxWidth, to - from));
      final left = math.max(from, math.min((box.maxWidth - width) / 2, to - width));
      return ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(
          left,
          padding.top + (AppLayout.of(context).isShort ? 8 : 14),
          box.maxWidth - left - width,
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
