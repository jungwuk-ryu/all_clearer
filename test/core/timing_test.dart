import 'dart:math' as math;

import 'package:allclearer/app/core/timing/golden_timing.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/core/timing/tap_profile.dart';
import 'package:flutter_test/flutter_test.dart';

double gaussian(math.Random r) =>
    math.sqrt(-2 * math.log(1 - r.nextDouble())) *
    math.cos(2 * math.pi * r.nextDouble());

void main() {
  group('Opening', () {
    final now = kst(2026, 12, 26, 21, 13, 7).epochUs;

    test('반복 시각은 한국 시간 기준으로 다음 순간을 찾는다', () {
      final cases = <Opening, DateTime>{
        RepeatOpening.onTheHour: kst(2026, 12, 26, 22),
        const RepeatOpening(RepeatUnit.hour, 30 * 60): kst(2026, 12, 26, 21, 30),
        const RepeatOpening(RepeatUnit.hour, 10 * 60): kst(2026, 12, 26, 22, 10),
        const RepeatOpening(RepeatUnit.minute): kst(2026, 12, 26, 21, 14),
        const RepeatOpening(RepeatUnit.minute, 30):
            kst(2026, 12, 26, 21, 13, 30),
        const RepeatOpening(RepeatUnit.day, 10 * 3600): kst(2026, 12, 27, 10),
        const RepeatOpening(RepeatUnit.day, 22 * 3600): kst(2026, 12, 26, 22),
        const RepeatOpening(RepeatUnit.day): kst(2026, 12, 27),
      };
      cases.forEach((opening, expected) {
        expect(instantOf(opening.nextUs(now)!), expected, reason: '$expected');
      });
    });

    test('바로 그 순간은 지나간 것으로 보지 않는다', () {
      final at = kst(2026, 12, 26, 22).epochUs;
      expect(RepeatOpening.onTheHour.nextUs(at), at);
      expect(RepeatOpening.onTheHour.nextUs(at + 1), at + 3600000000);
      expect(OnceOpening(at).nextUs(at), at);
      expect(OnceOpening(at).nextUs(at + 1), isNull);
    });

    test('막 열린 것은 한동안 지나간 것으로 치지 않는다', () {
      final at = kst(2026, 12, 26, 22).epochUs;
      const minute = 60000000;
      expect(OnceOpening(at).currentUs(at + 9 * minute), at);
      expect(OnceOpening(at).currentUs(at + 11 * minute), isNull);
      // 되풀이되는 시계는 "GO"만 보여주고 다음 차례를 셉니다.
      for (final unit in RepeatUnit.values) {
        final opening = RepeatOpening(unit);
        expect(opening.currentUs(at + 3000000), unit == RepeatUnit.day ? kst(2026, 12, 27).epochUs : at);
        expect(opening.currentUs(at + minute ~/ 2),
            opening.nextUs(at + minute ~/ 2));
      }
    });

    test('저장했다가 되살린다', () {
      for (final o in [
        OnceOpening(now),
        RepeatOpening.onTheHour,
        const RepeatOpening(RepeatUnit.day, 36000),
      ]) {
        expect(Opening.fromJson(o.toJson()), o);
      }
      expect(Opening.fromJson(null), isNull);
      expect(Opening.fromJson({'x': 1}), isNull);
    });

    test('이름표', () {
      expect(RepeatOpening.onTheHour.label, '매시 정각');
      expect(const RepeatOpening(RepeatUnit.hour, 1830).label, '매시 30분 30초');
      expect(const RepeatOpening(RepeatUnit.day, 36000).label, '매일 10:00');
    });
  });

  group('KST', () {
    test('기기 시간대와 상관없이 같은 순간을 가리킨다', () {
      expect(kst(2027, 1, 1), DateTime.utc(2026, 12, 31, 15));
      expect(spokenClock(kst(2027, 1, 1, 20)), '오후 8시');
      expect(spokenClock(kst(2027, 1, 1)), '오전 12시');
      expect(spokenClock(kst(2027, 1, 1, 12, 5)), '오후 12시 5분');
      expect(clockLabel(kst(2027, 1, 1, 9, 0, 5)), '09:00:05');
    });

    test('자정을 넘기면 오늘이 내일이 된다', () {
      final now = kst(2026, 12, 26, 23, 59);
      expect(friendlyDate(kst(2026, 12, 26), now: now), '오늘');
      expect(friendlyDate(kst(2026, 12, 27, 0, 1), now: now), '내일');
      expect(friendlyDate(kst(2027, 1, 8), now: now), '2027년 1월 8일 (금)');
    });
  });

  group('TapProfile', () {
    List<TapSample> taps(int n, {int down = -30000, int hold = 80000, int sigma = 20000, int seed = 1}) {
      final r = math.Random(seed);
      return [
        for (var i = 0; i < n; i++)
          () {
            final d = down + (gaussian(r) * sigma).round();
            return TapSample(downUs: d, upUs: d + hold);
          }(),
      ];
    }

    test('일정한 버릇을 찾아낸다', () {
      final p = TapProfile.fromTaps(taps(200), atUs: 0)!;
      expect(p.downBiasUs, closeTo(-30000, 5000));
      expect(p.upBiasUs, closeTo(50000, 5000));
      expect(p.sigmaUs, closeTo(20000, 5000));
    });

    test('놓친 탭 몇 번에는 흔들리지 않는다', () {
      final all = [
        ...taps(12),
        const TapSample(downUs: 210000, upUs: 290000),
        const TapSample(downUs: 900000, upUs: 980000),
      ];
      final p = TapProfile.fromTaps(all, atUs: 0)!;
      expect(p.upBiasUs, closeTo(50000, 18000));
    });

    test('기록이 모자라면 판단하지 않는다', () {
      expect(TapProfile.fromTaps(taps(4), atUs: 0), isNull);
    });

    test('새 기록 쪽으로 천천히 옮겨 간다', () {
      final old = TapProfile.fromTaps(taps(24), atUs: 0)!;
      final fresh =
          TapProfile.fromTaps(taps(10, down: 10000, seed: 5), atUs: 9)!;
      final merged = old.merge(fresh);
      expect(merged.upBiasUs, greaterThan(old.upBiasUs));
      expect(merged.upBiasUs, lessThan(fresh.upBiasUs));
      expect(merged.samples, 34);
      expect(TapProfile.fromJson(merged.toJson())!.upBiasUs, merged.upBiasUs);
    });
  });

  group('GoldenTiming', () {
    TapProfile profile({int up = 40000, int sigma = 25000}) => TapProfile(
        downBiasUs: up - 80000,
        upBiasUs: up,
        sigmaUs: sigma,
        samples: 20,
        updatedAtUs: 0);

    GoldenTiming golden(OpenStyle style, {TapProfile? p, int oneWay = 15000}) =>
        GoldenTiming.compute(
            style: style,
            oneWayUs: oneWay,
            jitterUs: 3000,
            clockErrorUs: 5000,
            profile: p);

    /// 실제로 수십만 번 눌러 본 평균 손해.
    double simulate(GoldenTiming g, OpenStyle style, int shiftUs) {
      final r = math.Random(4);
      var loss = 0.0;
      const n = 120000;
      for (var i = 0; i < n; i++) {
        final arrival = g.marginUs + shiftUs + gaussian(r) * g.sigmaUs;
        loss += arrival >= 0 ? arrival : style.earlyPenaltyUs;
      }
      return loss / n;
    }

    test('계산한 여유보다 앞이나 뒤로 옮기면 손해가 커진다', () {
      for (final style in OpenStyle.values) {
        final g = golden(style, p: profile());
        final best = simulate(g, style, 0);
        expect(simulate(g, style, -22000), greaterThan(best), reason: '$style');
        expect(simulate(g, style, 22000), greaterThan(best), reason: '$style');
        expect(
            best,
            closeTo(
                g.expectedDelayUs - g.lagUs + g.earlyRisk * style.earlyPenaltyUs,
                1500));
      }
    });

    test('일찍 눌렀을 때 손해가 클수록 여유를 더 둔다', () {
      final margins = [
        for (final s in OpenStyle.values) golden(s, p: profile()).marginUs,
      ];
      expect(margins[0], lessThan(margins[1]));
      expect(margins[1], lessThan(margins[2]));
    });

    test('서버까지 가는 시간만큼 미리 누르게 한다', () {
      final near = golden(OpenStyle.reload, p: profile(), oneWay: 5000);
      final far = golden(OpenStyle.reload, p: profile(), oneWay: 60000);
      expect(near.tapUs - far.tapUs, 55000);
      // 버튼이 켜져야 누를 수 있는 곳은 미리 누를 수 없습니다.
      final late = golden(OpenStyle.button, p: profile(), oneWay: 60000);
      final soon = golden(OpenStyle.button, p: profile(), oneWay: 5000);
      expect(late.travelUs, 0);
      expect(late.tapUs, soon.tapUs);
      expect(late.expectedDelayUs - soon.expectedDelayUs, 55000);
    });

    test('직접 옮기면 헛수고할 확률도 따라 바뀐다', () {
      final risks = [
        for (final nudge in [-60000, 0, 60000])
          GoldenTiming.compute(
            style: OpenStyle.reload,
            oneWayUs: 15000,
            jitterUs: 3000,
            clockErrorUs: 5000,
            profile: profile(),
            nudgeUs: nudge,
          ).earlyRisk,
      ];
      expect(risks[0], greaterThan(.5));
      expect(risks[1], lessThan(.1));
      expect(risks[2], lessThan(risks[1]));
    });

    test('손끝이 늦은 사람에게는 신호를 그만큼 먼저 준다', () {
      final slow = golden(OpenStyle.reload, p: profile(up: 90000));
      final fast = golden(OpenStyle.reload, p: profile(up: 0));
      expect(fast.beatUs - slow.beatUs, 90000);
      expect(fast.tapUs, slow.tapUs);
    });

    test('보정 전에는 신호를 옮기지 않는다', () {
      expect(golden(OpenStyle.reload).beatUs, 0);
      expect(golden(OpenStyle.strict).beatUs, 0);
    });
  });
}
