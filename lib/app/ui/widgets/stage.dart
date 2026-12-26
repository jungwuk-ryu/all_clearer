import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../core/cue/cue_plan.dart';
import '../../core/timing/countdown.dart';
import '../../core/timing/countdown_text.dart';
import '../../data/settings.dart';
import '../design/tokens.dart';
import 'digits.dart';
import 'frame_clock.dart';

/// 숫자와 선이 놓일 자리.
@immutable
class StageGeometry {
  const StageGeometry({
    required this.digits,
    Rect? counting,
    required this.lineY,
    required this.sunX,
    this.sunRadius = 9,
    this.bounce = 96,
  }) : counting = counting ?? digits;

  /// 숫자가 들어갈 칸.
  final Rect digits;

  /// 해가 튀는 동안의 칸. 해가 지나갈 자리를 비워 둡니다.
  final Rect counting;
  final double lineY;
  final double sunX;
  final double sunRadius;

  /// 해가 튀어 오르는 높이.
  final double bounce;

  @override
  bool operator ==(Object other) =>
      other is StageGeometry &&
      other.digits == digits &&
      other.counting == counting &&
      other.lineY == lineY &&
      other.sunX == sunX &&
      other.sunRadius == sunRadius &&
      other.bounce == bounce;

  @override
  int get hashCode => Object.hash(digits, counting, lineY, sunX, sunRadius, bounce);
}

/// 카운트다운이 벌어지는 무대.
///
/// 마지막 10초에는 해가 지평선 위에서 박자에 맞춰 튀고, 선에 닿을 때마다 숫자가
/// 두근거립니다. 포물선은 다음 착지 순간을 눈으로 예측하게 해 주므로, 숫자만 보고
/// 누를 때보다 박자를 타기 쉽습니다.
class StagePainter extends CustomPainter {
  StagePainter({
    required this.frame,
    required this.countdown,
    required this.canvasDigits,
    required this.geometry,
    this.readout = Readout.remaining,
    this.maxDigits = 220,
    this.showSun = true,
    this.showLine = false,
    this.flash = true,
  }) : super(repaint: frame);

  final FrameClock frame;
  final Countdown countdown;
  final DigitCanvas canvasDigits;
  final StageGeometry geometry;
  final Readout readout;
  final double maxDigits;
  final bool showSun;

  /// 배경에 지평선이 없을 때 선을 직접 그립니다.
  final bool showLine;
  final bool flash;

  static const _white = Color(0xFFFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final now = frame.nowUs;
    final left = countdown.leftUs(now);
    final beat = countdown.beatLeftUs(now);
    final pulse = beat < 12000000 ? beatPulse(-beat) : 0.0;

    if (showLine) _line(canvas, size, .55 + .45 * pulse);
    if (beat <= 10000000 && beat > -600000) _ripple(canvas, size, -beat);
    _digits(canvas, left, beat, pulse, now);
    if (showSun && beat <= 11000000 && beat > -260000) {
      _sun(canvas, size, -beat);
    }
  }

  void _digits(Canvas canvas, int left, int beat, double pulse, int now) {
    final counting = beat <= 10000000;
    final open = beat <= 0 && beat > -2600000;
    // 카운트가 시작되기 직전에 해가 튈 자리를 비켜 줍니다.
    final make = Curves.easeInOut
        .transform(((12000000 - beat) / 1000000).clamp(0.0, 1.0));
    final box = beat <= 0
        ? geometry.digits
        : Rect.lerp(geometry.digits, geometry.counting, make)!;
    final String text;
    var style = const DigitStyle();
    if (readout == Readout.clock && (!counting || beat < -2600000)) {
      text = serverClockText(countdown.clockUs(now));
      style = const DigitStyle(width: 62, weight: 560);
    } else {
      final view = countdownText(left, beat, nowUs: countdown.clockUs(now));
      text = view.text;
      style = DigitStyle(width: view.width, weight: view.weight.toDouble());
    }
    if (counting && beat > 0) {
      style = DigitStyle(
        width: math.min(151, style.width + 16 * pulse),
        weight: math.min(1000, style.weight + 90 * pulse),
      );
    }
    if (open) {
      // 빛이 차올라 배경이 밝아지면 글자는 어두워집니다.
      final bright =
          ((floodAt(-beat, flash: flash) - .45) / .3).clamp(0.0, 1.0);
      style = DigitStyle(
        width: style.width,
        weight: style.weight,
        color: Color.lerp(_white, Beam.ink, (bright * 8).round() / 8)!,
      );
    }

    // 10초에 들어서며 글자 수가 줄 때 크기가 갑자기 튀지 않게 합니다.
    final enter = counting && beat > 9400000
        ? Curves.easeOutCubic.transform((10000000 - beat) / 600000)
        : 1.0;
    final base = canvasDigits.fit(text, box.size, style, max: maxDigits);
    final scale = (.72 + .28 * enter) * (1 + .045 * pulse);
    canvasDigits.paint(canvas, text, box.center, base * scale, style);
  }

  void _line(Canvas canvas, Size size, double strength) {
    final y = geometry.lineY;
    final rect = Rect.fromLTWH(0, y - 1, size.width, 2);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.centerLeft,
          rect.centerRight,
          [
            for (final (i, c) in Beam.colors.indexed)
              Color.lerp(c, _white, .4)!
                  .withValues(alpha: (i == 0 || i == 3 ? .25 : 1) * strength),
          ],
          [0, .36, .68, 1],
        ),
    );
  }

  /// 해가 닿은 자리에서 빛이 선을 따라 퍼집니다.
  void _ripple(Canvas canvas, Size size, int offset) {
    final period = offset > -3000000 ? 500000 : 1000000;
    final age = (offset % period) / 420000;
    if (age > 1 || offset < -10000000) return;
    final reach = size.width * (.10 + .52 * Curves.easeOut.transform(age));
    final fade = (1 - age) * (1 - age);
    final y = geometry.lineY;
    canvas.drawRect(
      Rect.fromCenter(
          center: Offset(geometry.sunX, y), width: reach * 2, height: 3),
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          Offset(geometry.sunX, y),
          reach,
          [
            _white.withValues(alpha: .95 * fade),
            Beam.colors[0].withValues(alpha: .4 * fade),
            const Color(0x00FFFFFF),
          ],
          [0, .5, 1],
        ),
    );
  }

  void _sun(Canvas canvas, Size size, int offset) {
    final r = geometry.sunRadius;
    final y = geometry.lineY;
    final height = ballHeight(offset) * geometry.bounce;
    // 첫 박이 울리기 1초 전, 선 아래에서 떠오릅니다.
    final rise = ((offset + 11000000) / 260000).clamp(0.0, 1.0);
    // 선에 닿는 순간에는 납작해지고, 빠르게 움직일 때는 길쭉해집니다.
    final closeness = (1 - height / (r * 1.6)).clamp(0.0, 1.0);
    final squash = 1 + .32 * closeness;
    final center = Offset(geometry.sunX, y - height - r / squash);

    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, -40, size.width, y + 40));
    if (rise < 1) canvas.translate(0, (1 - rise) * r * 3);
    canvas
      ..drawCircle(
        center,
        r * 6,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(center, r * 6, [
            const Color(0x8FD6E2FF),
            const Color(0x335B78F5),
            const Color(0x004F6BF0),
          ], [
            0,
            .4,
            1
          ]),
      )
      ..drawOval(
        Rect.fromCenter(
            center: center, width: r * 2 * squash, height: r * 2 / squash),
        Paint()..color = _white,
      )
      ..restore();
    // 선 아래에 비친 빛.
    final near = 1 - height / geometry.bounce;
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(geometry.sunX, y + 5 + height * .22),
          width: r * (2.6 + 3 * (1 - near)),
          height: r * .7),
      Paint()
        ..blendMode = BlendMode.plus
        ..color = _white.withValues(alpha: (.10 + .34 * near) * rise)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  @override
  bool shouldRepaint(StagePainter old) =>
      old.geometry != geometry ||
      old.readout != readout ||
      old.countdown != countdown ||
      old.maxDigits != maxDigits;
}

/// 열린 뒤 빛이 차오르는 정도. [offsetUs]는 신호가 울린 뒤 지난 시간입니다.
double floodAt(int offsetUs, {required bool flash}) {
  if (offsetUs < 0) return 0;
  final t = offsetUs / 1e6;
  final peak = flash ? 1.0 : .42;
  // 신호와 동시에 밝아져야 하므로 차오르는 시간은 아주 짧게 둡니다.
  final up = (t / .09).clamp(0.0, 1.0);
  final down = Curves.easeInOut.transform(((t - 1.7) / .9).clamp(0.0, 1.0));
  return peak * up * (1 - down);
}
