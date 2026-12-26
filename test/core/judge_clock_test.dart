import 'package:allclearer/app/core/time/clock_fix.dart';
import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:flutter_test/flutter_test.dart';

const _source = SiteSource('ticket.example.com');
const _truth = 1790000000000000;

StandardMeasurement _standard({int errorUs = 4000}) => StandardMeasurement(
      clock: ClockFix(offsetUs: _truth, errorUs: errorUs, measuredAtUs: 0),
      via: StandardVia.ntp,
      servers: 4,
      agreed: 4,
    );

SiteMeasurement _site(List<int> gapsMs) => SiteMeasurement(
      readings: [
        for (final gap in gapsMs)
          ServerReading(
            offsetUs: _truth + gap * 1000,
            errorUs: 7000,
            maxErrorUs: 14000,
            requests: 6,
          ),
      ],
      measuredAtUs: 0,
      networkRttUs: 20000,
      httpRttUs: 21000,
      jitterUs: 2000,
      agreement: 1,
      steps: const [500000, 7000],
    );

void main() {
  test('표준시와 구별되지 않으면 일치로 보고 더 정밀한 표준시를 쓴다', () {
    final r = judgeClock(_source, _site([9]), _standard());
    expect(r.verdict, ClockVerdict.matched);
    expect(r.clock.offsetUs, _truth);
    expect(r.serverAheadUs, 9000);
  });

  test('연결마다 0~1초씩 다르게 늦으면 표시가 늦는 서버로 본다', () {
    // 2026-12-26 YES24에서 실제로 측정된 값.
    final r = judgeClock(_source, _site([-98, -448, -182]), _standard());
    expect(r.verdict, ClockVerdict.lagging);
    expect(r.clock.offsetUs, _truth);
    expect(r.serverClock!.offsetUs, _truth - 182000);
  });

  test('모든 서버가 한결같이 빠르면 서버 시계를 따른다', () {
    final r = judgeClock(_source, _site([2310, 2322, 2305]), _standard());
    expect(r.verdict, ClockVerdict.skewed);
    expect(r.clock.offsetUs, _truth + 2310000);
  });

  test('1초보다 많이 느리면 표시 지연으로 설명되지 않는다', () {
    final r = judgeClock(_source, _site([-4100, -4090, -4105]), _standard());
    expect(r.verdict, ClockVerdict.skewed);
  });

  test('물어볼 때마다 들쭉날쭉하면 표준시를 따른다', () {
    final r = judgeClock(_source, _site([357, 1063, 40]), _standard());
    expect(r.verdict, ClockVerdict.unstable);
    expect(r.clock.offsetUs, _truth);
  });

  test('표준시가 없으면 서버 시계를 그대로 쓴다', () {
    final r = judgeClock(_source, _site([-300]), null);
    expect(r.verdict, ClockVerdict.unverified);
    expect(r.clock.offsetUs, _truth - 300000);
  });

  test('사용자가 기준 시계를 고정할 수 있다', () {
    final r = judgeClock(_source, _site([-98, -448, -182]), _standard());
    expect(r.pinnedTo(ClockBasis.server).clock.offsetUs, _truth - 182000);
    expect(r.pinnedTo(ClockBasis.standard).clock.offsetUs, _truth);
    expect(r.pinnedTo(ClockBasis.auto).clock.offsetUs, _truth);
  });

  group('SiteSource', () {
    test('주소에서 측정에 필요한 부분만 고른다', () {
      final s = SiteSource.tryParse(
          'https://ticket.melon.com/performance/index.htm?prodId=1')!;
      expect(s.host, 'ticket.melon.com');
      expect(s.secure, isTrue);
      expect(s.key, 'site:ticket.melon.com');
      expect(SiteSource.tryParse('sugang.snu.ac.kr')!.host, 'sugang.snu.ac.kr');
      expect(SiteSource.tryParse('http://a.kr:8080')!.authority, 'a.kr:8080');
    });

    test('주소가 아니면 null', () {
      for (final bad in ['', '   ', '멜론티켓', 'javascript:alert(1)', 'ftp://a.kr']) {
        expect(SiteSource.tryParse(bad), isNull, reason: bad);
      }
    });

    test('JSON으로 저장했다가 되살린다', () {
      for (final source in const <TimeSource>[
        SiteSource('a.kr', port: 81, path: '/x', secure: false),
        StandardSource(),
        DeviceSource(),
      ]) {
        expect(TimeSource.fromJson(source.toJson()), source);
      }
    });
  });
}
