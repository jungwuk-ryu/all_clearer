import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:allclearer/app/ui/live/live_geometry.dart';
import 'package:allclearer/app/ui/live/result_panel.dart';
import 'package:allclearer/app/ui/live/result_scene.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/stage.dart';

/// 창을 마음대로 줄이고 늘려도 자리가 겹치지 않아야 합니다.
void main() {
  void checkAt(String name, Size size, EdgeInsets pad,
      {Rect? fold, required double text}) {
    final g = LiveGeometry.of(size, pad, fold: fold, text: text);
    final screen = Offset.zero & size;
    final stage = g.stage;

    for (final (label, box) in [
      ('숫자', stage.digits),
      ('세는 숫자', stage.counting),
      ('GO', stage.opened),
      ('시각', g.clock),
      ('조작 영역', g.panel),
    ]) {
      expect(box.width, greaterThan(0), reason: '$name $label');
      expect(box.height, greaterThan(0), reason: '$name $label');
      expect(screen.contains(box.topLeft), isTrue, reason: '$name $label');
      expect(box.right, lessThanOrEqualTo(size.width - pad.right),
          reason: '$name $label');
    }

    expect(stage.digits.top, greaterThanOrEqualTo(g.header.bottom),
        reason: '$name 숫자가 제목을 덮지 않는다');
    expect(g.clock.bottom, lessThan(stage.lineY), reason: '$name 시각은 선 위');
    expect(stage.digits.bottom, lessThanOrEqualTo(g.clock.top),
        reason: '$name 숫자와 시각');
    // 해가 가장 높이 튀어도 숫자를 가리지 않습니다.
    expect(stage.counting.bottom,
        lessThan(stage.lineY - stage.bounce - stage.sunRadius),
        reason: '$name 해가 튈 자리');

    if (g.side) {
      expect(g.panel.bottom, lessThan(stage.lineY), reason: '$name 선 위에 선다');
      expect(g.panel.left, greaterThan(stage.digits.right), reason: name);
      expect(g.panel.top, greaterThan(g.header.top + 44),
          reason: '$name 버튼 줄을 가리지 않는다');
    } else {
      expect(g.panel.top, greaterThan(stage.lineY), reason: '$name 선 아래');
      expect(g.panel.bottom,
          lessThanOrEqualTo(size.height - math.max(pad.bottom, 12)),
          reason: name);
      expect(g.panel.height, greaterThanOrEqualTo(180), reason: name);
    }
    expect(g.hint.top, greaterThan(stage.lineY), reason: '$name 안내는 선 아래');
    expect(g.hint.bottom, lessThanOrEqualTo(size.height), reason: '$name 안내');
    expect(g.hint.height, greaterThan((g.oneLine ? 23.3 : 46.5) * text),
        reason: '$name 안내가 잘리지 않는다');
    // 작은 창은 2:1입니다. 창 밖을 가리키거나 모양이 다르면 안드로이드가 무시합니다.
    final source = g.pipSource(size);
    expect(screen.expandToInclude(source), screen, reason: '$name 줄어들 자리');
    expect(source.width / source.height, closeTo(2, .001), reason: name);
    expect(source.contains(stage.digits.center), isTrue, reason: name);

    if (fold != null && !g.side) {
      expect(stage.lineY, closeTo(fold.top, 2), reason: '접힌 자리가 지평선');
      expect(g.panel.top, greaterThan(fold.bottom));
    }
    if (fold != null && g.side) {
      expect(stage.digits.right, lessThan(fold.left));
      expect(g.panel.left, greaterThan(fold.right));
    }
  }

  /// 기기에서 글자를 얼마나 키웠든 같은 규칙을 지켜야 합니다.
  void check(String name, Size size, EdgeInsets pad, {Rect? fold}) {
    for (final text in [1.0, 1.3, 1.5]) {
      checkAt('$name ×$text', size, pad, fold: fold, text: text);
    }
  }

  test('모든 기기에서 자리가 겹치지 않는다', () {
    for (final d in Device.all) {
      check(d.name, d.size, d.padding, fold: d.fold);
    }
  });

  test('분할 화면처럼 어떤 크기의 창이어도 겹치지 않는다', () {
    const pad = EdgeInsets.only(top: 24, bottom: 20);
    for (var w = 320.0; w <= 1400; w += 40) {
      for (var h = 360.0; h <= 1400; h += 40) {
        // 세로로 아주 짧고 좁은 창은 운영체제가 만들어 주지 않습니다.
        if (h < 560 && w < h * 1.05) continue;
        check('$w×$h', Size(w, h), pad);
      }
    }
  });

  test('옆 조작 영역이 낮으면 결과 버튼을 나란히 놓아 다 보인다', () {
    for (final d in Device.all) {
      final g = LiveGeometry.of(d.size, d.padding, fold: d.fold);
      final compact = g.panel.height < ResultPanel.heightFor(1);
      expect(g.panel.height, greaterThanOrEqualTo(compact ? 176 : 0),
          reason: d.name);
    }
  });

  test('휴대폰을 어떻게 눕혀도 숫자가 크고 버튼이 다 보인다', () {
    // 폭 360~440dp인 휴대폰을 가로로. 상태 막대와 내비게이션 버튼이 어디에 있든.
    for (var h = 360.0; h <= 440; h += 4) {
      for (final top in [0.0, 24.0, 32.0]) {
        for (final sides in const [(0.0, 48.0), (48.0, 32.0), (59.0, 59.0)]) {
          final size = Size(h * 2.17, h);
          final pad = EdgeInsets.fromLTRB(sides.$1, top, sides.$2, 0);
          final name = '${size.width.round()}×${h.round()} $pad';
          check(name, size, pad);
          final g = LiveGeometry.of(size, pad);
          expect(g.stage.digits.height, greaterThan(130), reason: name);
          expect(g.panel.height, greaterThanOrEqualTo(174), reason: name);
        }
      }
    }
  });

  testWidgets('결과 장면은 글자를 키워도 티켓과 글이 화면 안에 있다', (tester) async {
    for (final d in Device.all) {
      for (final text in [1.0, 1.3, 1.5]) {
        for (final won in [true, false]) {
          late ResultGeometry g;
          await tester.pumpWidget(MediaQuery(
            data: MediaQueryData(
              size: d.size,
              padding: d.padding,
              textScaler: TextScaler.linear(text),
              displayFeatures: [
                if (d.fold case final fold?)
                  ui.DisplayFeature(
                    bounds: fold,
                    type: ui.DisplayFeatureType.fold,
                    state: ui.DisplayFeatureState.postureHalfOpened,
                  ),
              ],
            ),
            child: Builder(builder: (context) {
              g = ResultGeometry.of(context, won: won);
              return const SizedBox();
            }),
          ));
          final name = '${d.name} ×$text ${won ? '성공' : '실패'}';
          final screen = d.padding.deflateRect(Offset.zero & d.size);
          expect(screen.expandToInclude(g.card), screen, reason: '$name 티켓');
          expect(screen.expandToInclude(g.words), screen, reason: '$name 글');
          expect(g.card.overlaps(g.words), isFalse, reason: name);
          if (g.align == Alignment.bottomCenter) {
            expect(g.words.bottom, lessThan(g.lineY), reason: '$name 선 위');
          }
          if (d.fold case final fold? when fold.height > fold.width) {
            expect(g.card.right, lessThan(fold.left), reason: name);
            expect(g.words.left, greaterThan(fold.right), reason: name);
          }
          // 성공했을 때는 말이 짧으므로, 눕힌 휴대폰에서도 버튼이 선에 걸치지 않습니다.
          if (won && text == 1 && g.align != Alignment.topCenter) {
            expect(g.align, Alignment.bottomCenter, reason: name);
          }
        }
      }
    }
  });
}
