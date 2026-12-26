import 'package:flutter/animation.dart';

import '../../core/cue/cue_plan.dart';
import '../../live/live_session.dart';
import '../widgets/frame_clock.dart';
import '../widgets/horizon.dart';
import '../widgets/stage.dart';

/// 카운트다운에 맞춰 밝아지는 지평선.
class LiveHorizon extends HorizonState {
  LiveHorizon(this._session, this._frame) {
    _frame.addListener(_update);
    _update();
  }

  final LiveSession _session;
  final FrameClock _frame;

  void _update() {
    final now = _frame.nowUs;
    final since = -_session.beatLeftUs(now);
    final flash = _session.services.store.settings.flash;
    var energy = _session.energyAt(now);
    if (since > -10500000 && since < 400000) {
      energy += .10 * beatPulse(since);
    } else if (since > 0) {
      // 열린 뒤에는 노을처럼 서서히 가라앉습니다.
      final t = ((since - 2000000) / 3000000).clamp(0.0, 1.0);
      energy = 1 - .5 * Curves.easeInOut.transform(t);
    }
    // 눈에 띄지 않는 변화로 배경 전체를 다시 그리지 않습니다.
    double step(double v) => (v * 240).round() / 240;
    set(
      energy: step(energy.clamp(0.0, 1.0)),
      flood: step(floodAt(since, flash: flash)),
    );
  }

  @override
  void dispose() {
    _frame.removeListener(_update);
    super.dispose();
  }
}
