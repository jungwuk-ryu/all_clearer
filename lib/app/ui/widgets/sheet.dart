import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/app_icons.dart';
import '../design/layout.dart';
import '../design/ramp.dart';
import '../design/system_bars.dart';
import '../design/tokens.dart';
import 'buttons.dart';
import 'prose.dart';

/// 아래에서 올라오는 시트. 넓은 화면에서는 가운데에 뜹니다.
///
/// 글자를 치는 칸이 있으면 [typing]을 켭니다.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool full = false,
  bool typing = false,
}) {
  final colors = AppColors.of(context);
  // 시트 안에서 또 시트를 열 때도 화면 전체를 보고 자리를 정합니다.
  final layout =
      AppLayout.of(Navigator.of(context, rootNavigator: true).context);
  final anchor = layout.sheetAnchor(typing: typing);
  Widget scoped(BuildContext context) =>
      AppColorsScope(colors: colors, child: Builder(builder: builder));

  if (layout.floatingSheets) {
    return showGeneralDialog<T>(
      context: context,
      anchorPoint: anchor,
      barrierDismissible: true,
      barrierLabel: '닫기',
      barrierColor: const Color(0x66060810),
      transitionDuration: Motion.normal,
      pageBuilder: (context, _, _) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 780),
              child: Material(
                color: colors.raised,
                clipBehavior: Clip.antiAlias,
                shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(32)),
                child: scoped(context),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, _, child) {
        final t = CurvedAnimation(parent: animation, curve: Motion.ease);
        return FadeTransition(
          opacity: t,
          child: ScaleTransition(
              scale: Tween(begin: .95, end: 1.0).animate(t), child: child),
        );
      },
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    anchorPoint: anchor,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: colors.raised,
    barrierColor: const Color(0x66060810),
    elevation: 0,
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(),
    shape: const RoundedSuperellipseBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
    ),
    builder: (context) => ConstrainedBox(
      // 열 때의 높이로 굳혀 두면 돌리거나 펼친 뒤에도 짧은 채로 남습니다.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * (full ? .97 : .92),
      ),
      // 어두운 카운트다운 위에 밝은 시트가 올라오면 내비게이션 버튼의 색도
      // 따라 바뀌어야 보입니다.
      child: SystemBars(over: colors.raised, child: scoped(context)),
    ),
  );
}

/// 시트의 뼈대: 제목, 스크롤되는 내용, 아래에 붙은 버튼.
class SheetScaffold extends StatelessWidget {
  const SheetScaffold({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.leading,
    this.expand = false,
  });

  final String title;
  final List<Widget> children;
  final Widget? footer;
  final Widget? leading;

  /// 내용이 적어도 시트를 끝까지 폅니다.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final media = MediaQuery.of(context);
    final bottom = math.max(media.viewInsets.bottom, media.padding.bottom);
    return Column(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 10, 6),
          child: Row(
            children: [
              ?leading,
              Expanded(
                child: Semantics(
                  header: true,
                  child: TitleText(title,
                      style: AppText.title.copyWith(color: colors.text)),
                ),
              ),
              PlainIconButton(AppIcons.close,
                  label: '닫기', onTap: () => Navigator.of(context).maybePop()),
            ],
          ),
        ),
        Flexible(
          fit: expand ? FlexFit.tight : FlexFit.loose,
          child: ListView(
            shrinkWrap: !expand,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
                20, 8, 20, footer == null ? 24 + bottom : 20),
            children: children,
          ),
        ),
        if (footer != null) ...[
          // 굴러 내려가는 내용이 버튼 앞에서 뚝 잘리지 않게 합니다.
          SizedBox(
            height: 0,
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              minHeight: 26,
              maxHeight: 26,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RampGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [colors.raised.withValues(alpha: 0), colors.raised],
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 14 + bottom),
            child: footer,
          ),
        ],
      ],
    );
  }
}

/// 되돌릴 수 없는 일을 하기 전에 한 번 묻습니다.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  String cancel = '취소',
  ButtonKind kind = ButtonKind.danger,
}) async =>
    await showAppSheet<bool>(
      context,
      builder: (context) => SheetScaffold(
        title: title,
        footer: Row(
          children: [
            Expanded(
              child: AppButton(cancel,
                  kind: ButtonKind.neutral,
                  onTap: () => Navigator.pop(context, false)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(action,
                  kind: kind,
                  onTap: () => Navigator.pop(context, true)),
            ),
          ],
        ),
        children: [
          Prose(message,
              style: AppText.body
                  .copyWith(color: AppColors.of(context).textDim)),
        ],
      ),
    ) ??
    false;
