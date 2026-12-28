import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:foldable/foldable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 조작 막대를 놓을 자리.
enum BarSide { bottom, leading, trailing }

/// 지금 창에 맞는 배치.
///
/// 기기 이름이 아니라 창의 크기와 접힘으로만 판단합니다. 그래서 아이패드의 분할
/// 화면이나 폴드의 멀티 윈도에서도 그때그때 알맞은 모양이 됩니다.
@immutable
class AppLayout {
  const AppLayout({
    required this.size,
    required this.bar,
    required this.twoPane,
    this.fold,
  });

  final Size size;
  final BarSide bar;

  /// 목록과 상세를 나란히 놓을 만큼 넓은지.
  final bool twoPane;

  /// 반쯤 접혀 있을 때 화면을 가르는 자리. 펴져 있으면 null.
  final Rect? fold;

  /// 노트북처럼 세워 둔 상태. 위쪽에 볼 것, 아래쪽에 누를 것을 놓습니다.
  bool get isTabletop => fold != null && fold!.width > fold!.height;

  /// 책처럼 반쯤 접은 상태.
  bool get isBook => fold != null && fold!.height > fold!.width;

  /// 시트를 아래에서 올리지 않고 가운데 띄울지.
  bool get floatingSheets => size.width >= 640 && size.height >= 480;

  /// 시트가 뜰 쪽을 가리키는 점. 반쯤 접힌 화면에서는 손이 닿는 아래쪽이나 오른쪽
  /// 면에 띄워 카운트다운을 가리지 않습니다. 세워 두고 글자를 칠 때는 키보드가
  /// 아래쪽 면을 차지하므로 위쪽 면에 띄웁니다.
  Offset sheetAnchor({bool typing = false}) => isTabletop && typing
      ? Offset.zero
      : Offset(size.width, size.height);

  /// 떠 있는 막대를 화면 끝에서 얼마나 떼어 놓을지. [inset]은 그쪽의 시스템 여백입니다.
  ///
  /// 홈 막대나 카메라 자리는 살짝 걸쳐도 되지만, 안드로이드의 내비게이션 버튼은
  /// 덮으면 둘 다 누르기 어려워집니다. 그 앞에 따로 세웁니다.
  static double barGap(double inset) =>
      hasButtons(inset) ? inset + 8 : math.max(14, inset - 6);

  /// 시스템 여백 [inset]에 안드로이드의 내비게이션 버튼 셋이 서 있는지. 제스처로 쓰는
  /// 기기의 홈 막대는 이보다 얇습니다.
  static bool hasButtons(double inset) =>
      defaultTargetPlatform == TargetPlatform.android && inset >= 40;

  /// 안드로이드의 작은 창(PiP)만 한지. 화면을 둘로 나눈 창도 이보다는 큽니다.
  static bool isTiny(Size size) => size.shortestSide < 200;

  /// 세로가 아주 짧은 창. 가로로 든 휴대폰이 이렇습니다.
  bool get isShort => size.height < 560;

  static AppLayout of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final features = MediaQuery.displayFeaturesOf(context);
    final padding = MediaQuery.paddingOf(context);
    Rect? fold;
    for (final feature in features) {
      final divides = feature.type == ui.DisplayFeatureType.fold ||
          feature.type == ui.DisplayFeatureType.hinge;
      if (divides && feature.state == ui.DisplayFeatureState.postureHalfOpened) {
        fold = feature.bounds;
      }
    }
    // iPhone Duo는 닫았을 때 가로로 넓적하고, 전면 카메라가 옆 막대와 한 줄에
    // 놓입니다. 이런 창에서는 막대를 오른쪽에 세워 세로 공간을 아낍니다.
    final squat = size.width >= 430 && size.height / size.width < 1.55;
    final duo = DuoMediaQuery.isFoldableOf(context);
    final wide = size.width >= 600;
    // 책처럼 접으면 왼쪽 면은 볼 것에 모두 내주고, 막대는 버튼이 모이는 오른쪽에
    // 세웁니다.
    final book = fold != null && fold.height > fold.width;
    final bar = !wide && !squat
        ? BarSide.bottom
        : duo || book || !wide || padding.right > padding.left + 20
            ? BarSide.trailing
            : BarSide.leading;
    return AppLayout(
      size: size,
      bar: bar,
      twoPane: size.width >= 840 && size.height >= 480 ||
          book && fold.left >= 320 && size.height >= 480,
      fold: fold,
    );
  }
}
