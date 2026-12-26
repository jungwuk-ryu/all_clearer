import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../core/time/monotonic_clock.dart';
import 'native_channel.dart';
import 'pip_output.dart';

PipOutput createPipOutput() => NativePip();

class NativePip implements PipOutput {
  bool _supported = false;
  final ValueNotifier<bool> _active = ValueNotifier(false);

  @override
  bool get isSupported => _supported;

  @override
  bool get showsApp => defaultTargetPlatform == TargetPlatform.android;

  @override
  ValueListenable<bool> get active => _active;

  @override
  Future<void> prepare() async {
    NativeChannel.listen((method, data) async {
      if (method == 'pip.active') _active.value = data == true;
    });
    _supported = await NativeChannel.call<bool>('pip.isSupported') ?? false;
  }

  Map<String, Object> _message(PipScene scene) =>
      {...scene.toMap(), 'now': MonotonicClock.instance.nowUs()};

  @override
  Future<bool> enter(PipScene scene) async =>
      await NativeChannel.call<bool>('pip.enter', _message(scene)) ?? false;

  @override
  void update(PipScene scene) {
    if (_supported) NativeChannel.call<void>('pip.update', _message(scene));
  }

  @override
  void setSource(Rect rect) {
    if (!_supported || !showsApp) return;
    NativeChannel.call<void>('pip.source', [
      for (final edge in [rect.left, rect.top, rect.right, rect.bottom])
        edge.round(),
    ]);
  }

  @override
  void setAutoEnter(bool enabled, PipScene? scene) {
    if (!_supported) return;
    NativeChannel.call<void>('pip.autoEnter', {
      'enabled': enabled,
      if (scene != null) ..._message(scene),
    });
  }

  @override
  Future<void> exit() async => NativeChannel.call<void>('pip.exit');
}
