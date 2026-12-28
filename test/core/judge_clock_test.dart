import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/core/time/clock_fix.dart';
import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:flutter_test/flutter_test.dart';

const _source = SiteSource('ticket.example.com');
const _truth = 1790000000000000;

StandardMeasurement _standard({int errorUs = 4000, int atUs = 0}) =>
    StandardMeasurement(
      clock: ClockFix(offsetUs: _truth, errorUs: errorUs, measuredAtUs: atUs),
      via: StandardVia.ntp,
      servers: 4,
      agreed: 4,
    );

ServerReading _read(int gapMs, {int maxErrorMs = 14, int bracketMs = 20}) =>
    ServerReading(
      offsetUs: _truth + gapMs * 1000,
      errorUs: maxErrorMs * 500,
      maxErrorUs: maxErrorMs * 1000,
      bracketUs: bracketMs * 1000,
      requests: 6,
    );

SiteMeasurement _site(List<int> gapsMs, {int atUs = 0}) =>
    _measured([for (final gap in gapsMs) _read(gap)], atUs: atUs);

SiteMeasurement _measured(List<ServerReading> readings, {int atUs = 0}) =>
    SiteMeasurement(
      readings: readings,
      measuredAtUs: atUs,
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

  test('늘 같은 만큼 1초 안쪽으로 늦어도 표시가 늦는 것으로 본다', () {
    // 서버가 한 대뿐이면 늦는 정도가 늘 같습니다. 시계가 정말 느린 것과 구별되지
    // 않으니, 틀렸을 때 덜 아픈 쪽을 고릅니다.
    final r = judgeClock(_source, _site([-500, -503, -498]), _standard());
    expect(r.verdict, ClockVerdict.lagging);
    expect(r.clock.offsetUs, _truth);
    expect(r.site!.spreadUs, 5000);
    // 표시가 앞서는 일은 없으므로, 빠른 것은 정말 빠른 것입니다.
    expect(judgeClock(_source, _site([500, 503, 498]), _standard()).verdict,
        ClockVerdict.skewed);
  });

  test('흐릿하게 읽은 것이 섞여도 또렷한 것으로 판단한다', () {
    // 세 번째 연결은 대답을 두 번 하다 말아서 ±400ms로밖에 모릅니다.
    final r = judgeClock(
      _source,
      _measured([
        _read(302),
        _read(298),
        _read(120, maxErrorMs: 400, bracketMs: 700),
      ]),
      _standard(),
    );
    expect(r.verdict, ClockVerdict.skewed);
    expect(r.clock.offsetUs, closeTo(_truth + 300000, 3000));
  });

  test('둘뿐이면 더 또렷하게 읽은 쪽을 따른다', () {
    // 두 번째로 재던 중에 끊겼습니다.
    for (final late in [330, 270]) {
      final r = judgeClock(
        _source,
        _measured([_read(300), _read(late, maxErrorMs: 50, bracketMs: 90)]),
        _standard(),
      );
      expect(r.verdict, ClockVerdict.skewed);
      expect(r.clock.offsetUs, _truth + 300000);
    }
  });

  test('흐릿하게 읽은 것뿐이면 맞는지 틀리는지 말하지 않는다', () {
    final blurred = _read(120, maxErrorMs: 400, bracketMs: 700);
    final r = judgeClock(_source, _measured([blurred]), _standard());
    expect(r.verdict, ClockVerdict.standardOnly);
    expect(r.clock.offsetUs, _truth);
    expect(r.failure, SyncFailure.timeout);
    // 흐릿해도 다르다는 것만은 확실하면 서버를 따릅니다.
    final far = _read(2300, maxErrorMs: 400, bracketMs: 700);
    expect(judgeClock(_source, _measured([far]), _standard()).verdict,
        ClockVerdict.skewed);
    // 견줄 표준시가 없으면 그것이라도 씁니다.
    expect(judgeClock(_source, _measured([blurred]), null).verdict,
        ClockVerdict.unverified);
  });

  test('두 시계를 잰 때가 떨어져 있으면 그사이 흐른 만큼 봐준다', () {
    const hour = 3600000000;
    expect(judgeClock(_source, _site([60]), _standard()).verdict,
        ClockVerdict.skewed);
    final kept = judgeClock(_source, _site([60]), _standard(atUs: hour));
    expect(kept.verdict, ClockVerdict.matched);
    expect(kept.clock.offsetUs, _truth);
  });

  test('표준시가 서버보다 훨씬 흐릿하면 견주지 않고 서버를 따른다', () {
    // UDP가 막히고 회선도 나빠서 표준시를 겨우 구했습니다.
    final rough = _standard(errorUs: 350000);
    final r = judgeClock(_source, _site([200]), rough);
    expect(r.verdict, ClockVerdict.unverified);
    expect(r.clock.offsetUs, _truth + 200000);
    expect(r.pinnedTo(ClockBasis.standard).clock.offsetUs, _truth);
    // 한 시간 전에 구한 것도 그만큼 흐려져 있습니다.
    expect(
        judgeClock(_source, _site([60], atUs: 3600000000), _standard()).verdict,
        ClockVerdict.unverified);
    // 조금 흐린 정도로는 바꾸지 않습니다.
    expect(judgeClock(_source, _site([20]), _standard(errorUs: 30000)).verdict,
        ClockVerdict.matched);
    // 흐릿해도 다르다는 것이 분명하면 다르다고 말합니다.
    expect(judgeClock(_source, _site([2310]), rough).verdict,
        ClockVerdict.skewed);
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
