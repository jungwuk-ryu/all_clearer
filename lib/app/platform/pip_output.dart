import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

export 'pip_output_web.dart' if (dart.library.io) 'pip_output_io.dart';

/// 작은 창이 그려야 하는 모든 것. 시각은 앱의 단조 시계(마이크로초) 기준입니다.
@immutable
class PipScene {
  const PipScene({
    required this.title,
    required this.openAtUs,
    required this.beatAtUs,
    required this.clockOffsetUs,
    required this.golden,
    this.flash = true,
  });

  final String title;

  /// 서버 시계로 오픈하는 순간.
  final int openAtUs;

  /// 누르라는 신호가 울리는 순간.
  final int beatAtUs;

  /// 단조 시계에 더하면 서버 시각(epoch)이 되는 값.
  final int clockOffsetUs;

  /// 골든 타이밍 보정이 들어갔는지.
  final bool golden;

  /// 열리는 순간 화면을 환하게 밝힐지.
  final bool flash;

  Map<String, Object> toMap() => {
        'title': title,
        'openAt': openAtUs,
        'beatAt': beatAtUs,
        'clockOffset': clockOffsetUs,
        'golden': golden,
        'flash': flash,
      };
}

/// 다른 앱 위에 카운트다운을 띄우는 쪽.
abstract class PipOutput {
  /// 이 기기에서 쓸 수 있는지. [prepare]가 끝난 뒤에 정해집니다.
  bool get isSupported;

  /// 앱 화면이 그대로 작은 창이 되는지(안드로이드).
  bool get showsApp;

  /// 지금 작은 창이 떠 있는지.
  ValueListenable<bool> get active;

  Future<void> prepare();

  Future<bool> enter(PipScene scene);

  /// 시계가 다시 맞춰졌거나 다음 회차로 넘어갔을 때.
  void update(PipScene scene);

  /// 앱 화면이 작은 창으로 줄어들 때 남길 자리. 창의 왼쪽 위에서부터 센 물리
  /// 픽셀입니다.
  void setSource(Rect rect);

  /// 앱을 벗어나는 순간 저절로 띄울지.
  void setAutoEnter(bool enabled, PipScene? scene);

  Future<void> exit();
}
