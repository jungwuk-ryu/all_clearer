import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// 셰이더를 한 번만 읽어 두고 함께 씁니다.
abstract final class AppShaders {
  static ui.FragmentProgram? _glass;
  static ui.FragmentProgram? _horizon;

  static ui.FragmentProgram? get glass => _glass;
  static ui.FragmentProgram? get horizon => _horizon;

  /// 앱을 켤 때 한 번 부릅니다. 읽지 못하면 셰이더 없이 그립니다.
  static Future<void> load() async {
    Future<ui.FragmentProgram?> read(String name) async {
      try {
        return await ui.FragmentProgram.fromAsset('shaders/$name.frag');
      } catch (error) {
        debugPrint('shader $name: $error');
        return null;
      }
    }

    final (glass, horizon) = await (read('glass'), read('horizon')).wait;
    _glass = glass;
    _horizon = horizon;
  }
}
