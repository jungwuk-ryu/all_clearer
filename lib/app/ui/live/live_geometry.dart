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
    required this.flat,
    required this.titleWidth,
    required this.clock,
    required this.panel,
    required this.hint,
    required this.oneLine,
    required this.side,
    required this.maxDigits,
  });

  final StageGeometry stage;

  /// 위쪽 버튼과 제목.
  final Rect header;

  /// 제목을 버튼 줄에 나란히 놓을지. 낮은 창에서는 그렇게 아낀 높이를 숫자에 줍니다.
  final bool flat;

  /// 제목을 버튼 아래에 놓을 때 뻗을 수 있는 폭. 버튼은 화면 끝까지 가지만 제목은
  /// 숫자 위에만 둡니다.
  final double titleWidth;

  /// 숫자 아래의 서버 시각.
  final Rect clock;

  /// 조작 영역.
  final Rect panel;

  /// 마지막 10초에 조작 영역 대신 나오는 안내.
  final Rect hint;

  /// 안내를 한 줄로 이을지. 낮은 창에서는 선 아래에 두 줄이 설 높이가 없습니다.
  final bool oneLine;

  /// 조작 영역이 옆에 있는지.
  final bool side;
  final double maxDigits;

  /// 앱 화면이 작은 창으로 줄어들 때 남길 자리. 작은 창과 같은 2:1로 숫자를 감싸서,
  /// 큰 숫자가 그대로 작은 숫자가 되게 합니다.
  Rect pipSource(Size size) {
    final digits = stage.digits;
    final width = math.min(digits.width, size.height * 2);
    final height = width / 2;
    return Rect.fromLTWH(
      digits.center.dx - width / 2,
      (digits.center.dy - height / 2).clamp(0.0, size.height - height),
      width,
      height,
    );
  }

  static const _page = 20.0;
  static const _headerHeight = 128.0;

  /// 머리글에서 글이 차지하는 높이. 기기에서 글자를 키우면 이만큼이 함께 커집니다.
  static const _headerText = 65.0;

  /// 제목이 버튼 줄로 올라왔을 때의 머리글.
  static const _flatHeight = 46.0;

  /// 조작 영역이 옆에 있을 때, 그 위를 지나가는 버튼 줄의 높이.
  static const _barHeight = 60.0;

  /// 조작 영역에 꼭 필요한 높이.
  static const panelHeight = 232.0;

  /// 옆에 놓은 조작 영역은 숫자와 함께 지평선 위에 섭니다. 선과는 이만큼 떨어집니다.
  static const _aboveLine = 22.0;

  /// [text]는 기기에서 키운 글자의 배율입니다.
  static LiveGeometry of(Size size, EdgeInsets pad,
      {Rect? fold, double text = 1}) {
    final top = pad.top + 8;
    final bottom = size.height - math.max(pad.bottom, 12) - 8;
    final left = pad.left + _page;
    final right = size.width - pad.right - _page;

    if (fold != null && fold.width > fold.height && fold.top > 200) {
      return _build(
        stageBox: Rect.fromLTRB(left, top, right, fold.top),
        lineY: fold.top - 1,
        text: text,
        panel: Rect.fromLTRB(
            left + math.max(0, (right - left - 560) / 2),
            fold.bottom + 16,
            right - math.max(0, (right - left - 560) / 2),
            bottom),
        side: false,
      );
    }
    if (fold != null && fold.height > fold.width) {
      final lineY = size.height * .68;
      return _build(
        stageBox: Rect.fromLTRB(left, top, fold.left - 12, bottom),
        lineY: lineY,
        text: text,
        panel: Rect.fromLTRB(
            fold.right + 20, top + _barHeight, right, lineY - _aboveLine),
        side: true,
        headerRight: right,
      );
    }
    final beside = size.width > size.height * 1.05 &&
        (size.width >= 680 || size.height < 560);
    if (beside) {
      final width = (size.width * .36).clamp(264.0, 360.0);
      final flat = size.height < 560;
      // 낮은 창에서는 결과를 묻는 버튼까지 들어갈 만큼 선을 내리되, 마지막 10초의
      // 한 줄이 설 자리는 남깁니다.
      final lineY = flat
          ? math.max(
              size.height * .78, math.min(top + 246, size.height - 74))
          : size.height * .70;
      return _build(
        stageBox: Rect.fromLTRB(left, top, right - width - 24, bottom),
        lineY: lineY,
        text: text,
        panel: flat
            ? Rect.fromLTRB(right - width, top + 56, right, lineY - 14)
            : Rect.fromLTRB(
                right - width, top + _barHeight, right, lineY - _aboveLine),
        side: true,
        flat: flat,
        headerRight: right,
        // 마지막 10초에는 조작 영역이 사라지므로 숫자가 화면 한가운데로 옵니다.
        finale: Rect.fromLTRB(left, top, right, bottom),
      );
    }
    final inset = math.max(0.0, (right - left - 560) / 2);
    final lineY = math.min(size.height * .62, bottom - panelHeight - 22);
    return _build(
      stageBox: Rect.fromLTRB(left, top, right, lineY),
      lineY: lineY,
      text: text,
      panel: Rect.fromLTRB(left + inset, lineY + 22, right - inset, bottom),
      side: false,
    );
  }

  static LiveGeometry _build({
    required Rect stageBox,
    required double lineY,
    required double text,
    required Rect panel,
    required bool side,
    bool flat = false,
    double? headerRight,
    Rect? finale,
  }) {
    final last = finale ?? stageBox;
    final room = lineY - stageBox.top;
    // 제목 아래에 숫자가 설 높이가 모자라면 제목을 버튼 줄로 올립니다.
    final tall = _headerHeight + _headerText * (text - 1);
    final low = flat || room - tall <= 122;
    final header = Rect.fromLTRB(
        stageBox.left,
        stageBox.top,
        headerRight ?? stageBox.right,
        stageBox.top + (low ? _flatHeight : tall));
    final under = header.bottom + (low ? 10 : 6);
    final gap = low ? 16.0 : 30.0;
    final clock = Rect.fromLTRB(
        stageBox.left, lineY - gap - 24, stageBox.right, lineY - gap);
    final bounce = (room * .24).clamp(40.0, 128.0);
    final radius = (room * .022).clamp(7.0, 13.0);
    return LiveGeometry(
      header: header,
      flat: low,
      titleWidth: stageBox.width,
      clock: clock,
      panel: panel,
      hint: Rect.fromLTRB(last.left, lineY + 26, last.right,
          lineY + 38 + (flat ? 24 : 48) * text),
      oneLine: flat,
      side: side,
      maxDigits: math.min(stageBox.width * .58, 440),
      stage: StageGeometry(
        digits: Rect.fromLTRB(
            stageBox.left, under, stageBox.right, clock.top - 8),
        counting: Rect.fromLTRB(last.left, stageBox.top + 12, last.right,
            lineY - bounce - radius * 2 - 10),
        opened: Rect.fromLTRB(last.left, finale == null ? under : last.top + 12,
            last.right, clock.top + (finale == null ? -8 : 10)),
        lineY: lineY,
        sunX: last.center.dx,
        sunRadius: radius,
        bounce: bounce,
      ),
    );
  }
}
