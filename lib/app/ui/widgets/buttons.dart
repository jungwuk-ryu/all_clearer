import 'package:flutter/widgets.dart';

import '../design/glass.dart';
import '../design/tokens.dart';
import 'pressable.dart';

enum ButtonKind {
  /// 화면에서 가장 중요한 행동 하나.
  primary,

  /// 그다음 행동.
  neutral,

  /// 지우기처럼 되돌릴 수 없는 행동.
  danger,

  /// 어두운 라이브 화면 위의 밝은 버튼.
  bright,
}

class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    required this.onTap,
    this.icon,
    this.kind = ButtonKind.primary,
    this.compact = false,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final ButtonKind kind;
  final bool compact;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final (background, foreground) = switch (kind) {
      ButtonKind.primary => (colors.text, colors.background),
      ButtonKind.neutral => (colors.fill, colors.text),
      ButtonKind.danger => (colors.danger.withValues(alpha: .12), colors.danger),
      ButtonKind.bright => (const Color(0xFFFFFFFF), Beam.ink),
    };
    final enabled = onTap != null;
    final height = compact ? 42.0 : 54.0;
    return Pressable(
      onTap: onTap,
      label: label,
      child: AnimatedOpacity(
        duration: Motion.quick,
        opacity: enabled ? 1 : .38,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          width: expand ? double.infinity : null,
          alignment: expand ? Alignment.center : null,
          padding: EdgeInsets.symmetric(
              horizontal: compact ? 16 : 22, vertical: compact ? 8 : 12),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: background,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 17 : 20, color: foreground),
                SizedBox(width: compact ? 6 : 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (compact ? AppText.label : AppText.bodyStrong)
                      .copyWith(color: foreground, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 둥근 유리 버튼.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.size = 46,
    this.active,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;

  /// 켜고 끄는 버튼이면 지금 상태.
  final bool? active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dim = active == false;
    return Pressable(
      onTap: onTap,
      label: label,
      selected: active,
      scale: .9,
      child: Glass(
        child: SizedBox.square(
          dimension: size,
          child: AnimatedOpacity(
            duration: Motion.quick,
            opacity: dim ? .45 : 1,
            child: Icon(icon, size: size * .46, color: color ?? colors.text),
          ),
        ),
      ),
    );
  }
}

/// 배경 없는 아이콘 버튼.
class PlainIconButton extends StatelessWidget {
  const PlainIconButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.color,
    this.size = 22,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        label: label,
        scale: .88,
        child: SizedBox.square(
          dimension: 44,
          child: Icon(icon,
              size: size, color: color ?? AppColors.of(context).textDim),
        ),
      );
}

/// 글자만 있는 버튼.
class PlainTextButton extends StatelessWidget {
  const PlainTextButton(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        label: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(
            label,
            style:
                AppText.label.copyWith(color: AppColors.of(context).textDim),
          ),
        ),
      );
}
