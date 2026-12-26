import 'package:flutter/widgets.dart';

import 'design/tokens.dart';

/// 화면 전체를 바꾸는 장면 전환. 살짝 커지며 나타납니다.
class SceneRoute<T> extends PageRouteBuilder<T> {
  SceneRoute({required WidgetBuilder builder, super.fullscreenDialog})
      : super(
          transitionDuration: const Duration(milliseconds: 380),
          reverseTransitionDuration: Motion.normal,
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, animation, _, child) {
            if (MediaQuery.disableAnimationsOf(context)) return child;
            final t = CurvedAnimation(parent: animation, curve: Motion.ease);
            return FadeTransition(
              opacity: CurvedAnimation(
                  parent: animation, curve: const Interval(0, .6)),
              child: ScaleTransition(
                scale: Tween(begin: .94, end: 1.0).animate(t),
                child: child,
              ),
            );
          },
        );
}
