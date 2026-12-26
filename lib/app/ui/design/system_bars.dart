import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'layout.dart';
import 'ramp.dart';

/// 상태 막대와 내비게이션 바를 비워 화면이 끝까지 이어지게 하고, 그 위의 아이콘을
/// 화면 색에서 잘 보이는 쪽으로 맞춥니다.
///
/// Flutter가 마련해 둔 `SystemUiOverlayStyle.light`와 `dark`는 쓰지 않습니다.
/// 안드로이드 14까지는 내비게이션 바를 새까맣게 칠해서 밝은 화면 아래에 검은 띠가
/// 생깁니다.
class SystemBars extends StatelessWidget {
  const SystemBars({
    super.key,
    required this.over,
    this.scrolls = false,
    required this.child,
  });

  /// 막대가 놓이는 화면의 색.
  final Color over;

  /// 내용이 내비게이션 바 밑을 지나가는 화면인지.
  ///
  /// 안드로이드는 버튼이 잘 보이라고 바 뒤에 반투명한 판을 깔아 주는데, 화면과 색이
  /// 달라 띠처럼 보입니다. 그 판은 끄고, 내용이 지나가는 화면에서만 버튼 자리에서
  /// 내용을 서서히 지웁니다.
  final bool scrolls;
  final Widget child;

  static const _clear = Color(0x00000000);

  static SystemUiOverlayStyle styleOver(Color page, EdgeInsets inset) {
    final isDark = page.computeLuminance() < .5;
    final icons = isDark ? Brightness.light : Brightness.dark;
    // 안드로이드 9까지는 화면이 내비게이션 바 밑으로 들어가지 않아 여백이 없습니다.
    // 비워 두면 창의 바탕색이 드러나므로 화면과 같은 색으로 칠합니다.
    final covered = inset.left > 0 || inset.right > 0 || inset.bottom > 0;
    return SystemUiOverlayStyle(
      statusBarColor: _clear,
      statusBarIconBrightness: icons,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: covered ? _clear : page,
      systemNavigationBarDividerColor: _clear,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: styleOver(over, inset),
      // 돌리거나 접을 때 버튼이 나타났다 사라져도 화면은 그대로 남아야 합니다.
      child: scrolls
          ? Stack(
              fit: StackFit.passthrough,
              children: [
                child,
                if (AppLayout.hasButtons(inset.bottom))
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: inset.bottom,
                    child: ButtonFade(over),
                  ),
              ],
            )
          : child,
    );
  }
}

/// 내비게이션 버튼 밑으로 들어가는 내용을 지우는 안개.
class ButtonFade extends StatelessWidget {
  const ButtonFade(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RampGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0),
                color.withValues(alpha: .84),
                color.withValues(alpha: .96),
              ],
              stops: const [0, .36, 1],
            ),
          ),
        ),
      );
}
