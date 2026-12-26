import 'package:flutter/widgets.dart';

import '../design/app_icons.dart';
import '../design/tokens.dart';
import 'pressable.dart';
import 'prose.dart';

/// 바탕 위에 놓인 둥근 면.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = Corner.large,
    this.color,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        padding: padding,
        decoration: ShapeDecoration(
          color: color ?? AppColors.of(context).surface,
          shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(radius)),
        ),
        child: child,
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(text,
                    style: AppText.heading
                        .copyWith(color: AppColors.of(context).text)),
              ),
            ),
            ?trailing,
          ],
        ),
      );
}

class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(left: indent),
        child: SizedBox(
          height: 1,
          width: double.infinity,
          child: ColoredBox(color: AppColors.of(context).line),
        ),
      );
}

/// 설정과 목록의 한 줄.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showCaret = false,
    this.titleColor,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showCaret;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 58),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 14)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: AppText.bodyStrong
                          .copyWith(color: titleColor ?? colors.text)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Prose(subtitle!,
                        style: AppText.caption.copyWith(color: colors.textDim)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            if (showCaret) ...[
              const SizedBox(width: 6),
              Icon(AppIcons.caretRight, size: 15, color: colors.textFaint),
            ],
          ],
        ),
      ),
    );
    return onTap == null ? row : Pressable(onTap: onTap, scale: .985, child: row);
  }
}

/// 한 덩어리로 묶인 줄들.
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, required this.children, this.indent = 18});

  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) => Panel(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) Hairline(indent: indent),
              child,
            ],
          ],
        ),
      );
}

/// 작은 알약 모양 표식.
class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    this.icon,
    this.color,
    this.background,
    this.dot = false,
  });

  final String text;
  final IconData? icon;
  final Color? color;
  final Color? background;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = color ?? colors.textDim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: background ?? colors.fill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 13, color: ink),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.tiny.copyWith(color: ink)),
          ),
        ],
      ),
    );
  }
}
