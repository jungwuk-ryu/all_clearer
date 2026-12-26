import 'package:material_ui/material_ui.dart';

import '../design/app_icons.dart';
import '../design/tokens.dart';
import 'buttons.dart';

/// 글을 적는 칸.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.icon,
    this.onChanged,
    this.onSubmitted,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.action,
    this.autofocus = false,
    this.focusNode,
    this.maxLength,
    this.autocorrect = true,
  });

  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final TextInputAction? action;
  final bool autofocus;
  final FocusNode? focusNode;
  final int? maxLength;
  final bool autocorrect;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: EdgeInsets.only(left: icon == null ? 18 : 14, right: 4),
      decoration: ShapeDecoration(
        color: colors.fill,
        shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Corner.medium)),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 19, color: colors.textFaint),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              maxLines: maxLines,
              minLines: minLines,
              maxLength: maxLength,
              keyboardType: keyboardType,
              textInputAction: action,
              autocorrect: autocorrect,
              cursorColor: colors.accent,
              cursorWidth: 2,
              keyboardAppearance: colors.brightness,
              style: AppText.bodyStrong.copyWith(color: colors.text),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
                hintText: hint,
                hintStyle: AppText.body.copyWith(color: colors.textFaint),
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox(width: 12)
                : PlainIconButton(
                    AppIcons.close,
                    size: 16,
                    label: '지우기',
                    onTap: () {
                      controller.clear();
                      onChanged?.call('');
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
