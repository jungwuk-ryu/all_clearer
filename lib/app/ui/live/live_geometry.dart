import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../widgets/stage.dart';

/// 라이브 화면의 자리 배치.
///
/// 화면이 어떤 모양이든 규칙은 하나입니다. 지평선 위에는 볼 것, 아래나 옆에는 누를
/// 것을 놓습니다. 반쯤 접힌 화면에서는 접힌 자리가 그대로 지평선이 됩니다.
@immutable
class LiveGeometry {
  const LiveGeometry({
    required this.stage,
    required this.header,
    required this.clock,
    required this.panel,
    required this.hint,
    required this.side,
    required this.maxDigits,
  });

  final StageGeometry stage;

  /// 위쪽 버튼과 제목.
  final Rect header;

  /// 숫자 아래의 서버 시각.
  final Rect clock;

  /// 조작 영역.
  final Rect panel;

  /// 마지막 10초에 조작 영역 대신 나오는 한 줄.
  final Rect hint;

  /// 조작 영역이 옆에 있는지.
  final bool side;
  final double maxDigits;

  static const _page = 20.0;
  static const _headerHeight = 126.0;

  /// 조작 영역에 꼭 필요한 높이.
  static const panelHeight = 232.0;

  static LiveGeometry of(Size size, EdgeInsets pad, {Rect? fold}) {
    final top = pad.top + 8;
    final bottom = size.height - math.max(pad.bottom, 12) - 8;
    final left = pad.left + _page;
    final right = size.width - pad.right - _page;

    if (fold != null && fold.width > fold.height && fold.top > 200) {
      return _build(
        stageBox: Rect.fromLTRB(left, top, right, fold.top),
        lineY: fold.top - 1,
        panel: Rect.fromLTRB(
            left + math.max(0, (right - left - 560) / 2),
            fold.bottom + 16,
            right - math.max(0, (right - left - 560) / 2),
            bottom),
        side: false,
      );
    }
    if (fold != null && fold.height > fold.width) {
      return _build(
        stageBox: Rect.fromLTRB(left, top, fold.left - 12, bottom),
        lineY: size.height * .68,
        panel: Rect.fromLTRB(fold.right + 20, top, right, bottom),
        side: true,
      );
    }
    final beside = size.width > size.height * 1.05 &&
        (size.width >= 680 || size.height < 560);
    if (beside) {
      final width = (size.width * .36).clamp(264.0, 360.0);
      return _build(
        stageBox: Rect.fromLTRB(left, top, right - width - 24, bottom),
        lineY: size.height * (size.height < 560 ? .76 : .70),
        panel: Rect.fromLTRB(right - width, top, right, bottom),
        side: true,
      );
    }
    final inset = math.max(0.0, (right - left - 560) / 2);
    final lineY = math.min(size.height * .62, bottom - panelHeight - 22);
    return _build(
      stageBox: Rect.fromLTRB(left, top, right, lineY),
      lineY: lineY,
      panel: Rect.fromLTRB(left + inset, lineY + 22, right - inset, bottom),
      side: false,
    );
  }

  static LiveGeometry _build({
    required Rect stageBox,
    required double lineY,
    required Rect panel,
    required bool side,
  }) {
    final header = Rect.fromLTWH(
        stageBox.left, stageBox.top, stageBox.width, _headerHeight);
    final room = lineY - stageBox.top;
    // 아주 납작한 창에서는 제목 아래 공간이 모자라므로 숫자가 제목 옆까지 올라옵니다.
    final under = room > 250 ? header.bottom + 6 : stageBox.top + 46;
    final gap = room > 250 ? 30.0 : 16.0;
    final clock = Rect.fromLTRB(
        stageBox.left, lineY - gap - 24, stageBox.right, lineY - gap);
    final bounce = (room * .24).clamp(40.0, 128.0);
    final radius = (room * .022).clamp(7.0, 13.0);
    return LiveGeometry(
      header: header,
      clock: clock,
      panel: panel,
      hint: Rect.fromLTRB(
          stageBox.left, lineY + 26, stageBox.right, lineY + 86),
      side: side,
      maxDigits: math.min(stageBox.width * .62, 440),
      stage: StageGeometry(
        digits: Rect.fromLTRB(
            stageBox.left, under, stageBox.right, clock.top - 8),
        counting: Rect.fromLTRB(stageBox.left, stageBox.top + 12,
            stageBox.right, lineY - bounce - radius * 2 - 10),
        lineY: lineY,
        sunX: stageBox.center.dx,
        sunRadius: radius,
        bounce: bounce,
      ),
    );
  }
}
