import 'dart:async';

import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/core/time/clock_fix.dart';
import 'package:allclearer/app/core/time/clock_service.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_services.dart';

/// 원하는 순간에 답하거나 터지는 측정기.
class _Backend extends FakeBackend {
  _Backend(super.clock, super.offsetUs);

  Object? error;
  Completer<void>? gate;

  /// 가장 최근에 재기 시작한 쪽에 도중 상황을 알리는 길.
  void Function(SyncProgress progress)? report;

  /// 문이 열리기 전에 알려 주는 중간 결과를 얼마나 또렷하게 읽었는지.
  int? hintBracketUs;

  /// 표준시를 구하는 데 걸리는 시간.
  Completer<void>? standardGate;
  SamplingPlan? plan;

  /// 초가 바뀌는 순간을 가둔 폭. 대답이 한두 번 오다 끊기면 몇백 ms가 됩니다.
  int bracketUs = 0;

  /// 표준시를 구한 오차.
  int standardErrorUs = 2600;

  /// 재는 동안 벌어지는 일.
  void Function()? during;

  @override
  Future<StandardMeasurement?> measureStandard() async {
    await standardGate?.future;
    final fine = await super.measureStandard();
    return fine == null
        ? null
        : StandardMeasurement(
            clock: ClockFix(
                offsetUs: fine.clock.offsetUs,
                errorUs: standardErrorUs,
                measuredAtUs: fine.clock.measuredAtUs),
            via: fine.via,
            servers: fine.servers,
            agreed: fine.agreed,
          );
  }

  /// [bracket] 폭까지 좁힌 도중 상황.
  SyncProgress hint(int bracket) => SyncProgress(
        requests: 5,
        errorUs: 9000,
        rttUs: rttUs,
        soFar: SiteMeasurement(
          readings: [
            ServerReading(
              offsetUs: offsetUs + serverAheadUs,
              errorUs: bracket ~/ 2,
              maxErrorUs: bracket,
              bracketUs: bracket,
              requests: 5,
            ),
          ],
          measuredAtUs: clock.nowUs(),
          networkRttUs: rttUs,
          httpRttUs: rttUs,
          jitterUs: jitterUs,
          agreement: 1,
          steps: const [500000, 9000],
        ),
      );

  @override
  Future<SiteMeasurement> measureSite(
    SiteSource site, {
    SamplingPlan plan = const SamplingPlan(),
    void Function(SyncProgress progress)? onProgress,
    Future<void>? enough,
  }) async {
    this.plan = plan;
    report = onProgress;
    if (hintBracketUs case final bracket?) onProgress?.call(hint(bracket));
    await gate?.future;
    during?.call();
    if (error case final e?) {
      siteCalls++;
      throw e;
    }
    final fine = await super.measureSite(site,
        plan: plan, onProgress: onProgress, enough: enough);
    if (bracketUs == 0) return fine;
    return SiteMeasurement(
      readings: [
        ServerReading(
          offsetUs: fine.readings.first.offsetUs - bracketUs ~/ 3,
          errorUs: bracketUs ~/ 2,
          maxErrorUs: bracketUs,
          bracketUs: bracketUs,
          requests: 2,
        ),
      ],
      measuredAtUs: fine.measuredAtUs,
      networkRttUs: fine.networkRttUs,
      httpRttUs: fine.httpRttUs,
      jitterUs: fine.jitterUs,
      agreement: 1,
      steps: const [500000],
    );
  }
}

void main() {
  const offset = 1800000000000000;
  const site = SiteSource('ticket.melon.com');
  late ManualClock clock;
  late _Backend backend;
  late ClockService service;

  setUp(() {
    clock = ManualClock(1000000);
    backend = _Backend(clock, offset);
    service = ClockService(backend: backend, clock: clock);
  });

  test('재기 전에는 표준시로 대신한다', () async {
    final state = service.stateOf(site);
    expect(state.borrowsStandard, isFalse, reason: '표준시도 아직 모릅니다');
    await service.standard();
    expect(state.borrowsStandard, isTrue);
    expect(state.clock.offsetUs, offset);

    await state.sync();
    expect(state.borrowsStandard, isFalse);
    expect(state.phase, SyncPhase.ready);
  });

  test('같은 곳은 여러 화면에서 불러도 한 번만 잰다', () async {
    backend.gate = Completer();
    final a = service.sync(site);
    final b = service.stateOf(site).sync(force: true);
    backend.gate!.complete();
    expect(await a, same(await b));
    expect(backend.siteCalls, 1);
  });

  test('3분이 지나기 전에는 다시 재지 않는다', () async {
    await service.sync(site);
    clock.advance(const Duration(minutes: 2, seconds: 59));
    await service.sync(site);
    expect(backend.siteCalls, 1);
    clock.advance(const Duration(seconds: 2));
    await service.sync(site);
    expect(backend.siteCalls, 2);
    await service.sync(site, force: true);
    expect(backend.siteCalls, 3);
  });

  test('표준시를 알면 그 근처부터 확인해 요청을 아낀다', () async {
    await service.sync(site);
    expect(backend.plan!.guesses.single.offsetUs, offset);

    backend.online = false;
    final blind = ClockService(backend: backend, clock: clock);
    await blind.sync(site);
    expect(backend.plan!.guesses, isEmpty);
  });

  test('사이트를 못 재면 표준시로, 표준시도 없으면 기기 시계로 간다', () async {
    backend.error = const SyncException(SyncFailure.timeout);
    final result = await service.sync(site);
    expect(result.verdict, ClockVerdict.standardOnly);
    expect(result.failure, SyncFailure.timeout);
    expect(result.clock.offsetUs, offset);

    backend.online = false;
    final alone = ClockService(backend: backend, clock: clock);
    final last = await alone.sync(site);
    expect(last.verdict, ClockVerdict.deviceOnly);
    // 연결이 돌아오면 3분을 기다리지 않고 바로 다시 잽니다.
    backend
      ..online = true
      ..error = null;
    expect((await alone.sync(site)).verdict, isNot(ClockVerdict.deviceOnly));
  });

  test('기기 시계로 셀 때는 그 시계가 고쳐지면 바로 따라간다', () async {
    backend.online = false;
    final alone = ClockService(
      backend: backend,
      clock: clock,
      wallUs: () => clock.us + offset + backend.deviceAheadUs,
    );
    final state = alone.stateOf(site);
    await state.sync();
    expect(state.result!.verdict, ClockVerdict.deviceOnly);
    expect(state.clock.offsetUs, offset + backend.deviceAheadUs);

    // 자동 시간 설정이 폰의 시계를 바로잡습니다.
    backend.deviceAheadUs = 0;
    expect(state.clock.offsetUs, offset);
    expect(alone.standardNowUs(), clock.us + offset);
  });

  test('뜻밖의 오류는 알리되 시계는 멈추지 않는다', () async {
    final reported = <Object>[];
    late SyncResult result;
    await runZonedGuarded(() async {
      backend.error = StateError('bug');
      result = await service.sync(site);
    }, (error, _) => reported.add(error));
    expect(reported.single, isA<StateError>());
    expect(result.verdict, ClockVerdict.standardOnly);
    expect(result.failure, SyncFailure.other);
    expect(service.stateOf(site).isMeasuring, isFalse);
  });

  test('지금 누구의 시계로 세는지 그대로 말한다', () async {
    ClockOwner owner(ClockState state, [ClockBasis basis = ClockBasis.auto]) =>
        state.ownerFor(basis);
    final state = service.stateOf(site);
    expect(owner(state), ClockOwner.device, reason: '아무것도 모를 때');
    await service.standard();
    expect(owner(state), ClockOwner.standard, reason: '서버는 아직 재기 전');
    await state.sync();
    expect(owner(state), ClockOwner.server);
    expect(owner(state, ClockBasis.standard), ClockOwner.standard);
    expect(owner(state, ClockBasis.server), ClockOwner.server);

    // 서버의 표시가 늦게 바뀌는 곳에서는 표준시로 셉니다.
    backend.serverAheadUs = -400000;
    await state.sync(force: true);
    expect(state.result!.verdict, ClockVerdict.lagging);
    expect(owner(state), ClockOwner.standard);
    expect(owner(state, ClockBasis.server), ClockOwner.server);

    expect(owner(service.stateOf(const DeviceSource())), ClockOwner.device);
    final standard = service.stateOf(const StandardSource());
    await standard.sync();
    expect(owner(standard), ClockOwner.standard);

    // 표준시도 구하지 못했다가 나중에 구하면 이름도 함께 바뀝니다.
    backend.online = false;
    final alone = ClockService(backend: backend, clock: clock);
    final lonely = alone.stateOf(site);
    await lonely.sync();
    expect(owner(lonely), ClockOwner.device);
    backend.online = true;
    await alone.standard();
    expect(owner(lonely), ClockOwner.standard);
    expect(lonely.clock.offsetUs, offset);
  });

  test('시계를 고정하면 자동 판정보다 앞선다', () async {
    backend.serverAheadUs = 3000000;
    final state = service.stateOf(site);
    await state.sync();
    expect(state.result!.verdict, ClockVerdict.skewed);
    expect(state.clock.offsetUs, closeTo(offset + 3000000, 1000));
    expect(state.clockFor(ClockBasis.standard).offsetUs, offset);
    expect(state.clockFor(ClockBasis.server).offsetUs,
        closeTo(offset + 3000000, 1000));
  });

  group('먼저 잘 재어 둔 시계를', () {
    const ahead = 2310000;

    /// 서버가 2.31초 빠른 것을 재어 둡니다.
    Future<ClockState> measured() async {
      backend.serverAheadUs = ahead;
      final state = service.stateOf(site);
      await state.sync();
      expect(state.result!.verdict, ClockVerdict.skewed);
      clock.advance(const Duration(minutes: 5));
      return state;
    }

    test('다시 재다 실패했다고 버리지 않는다', () async {
      final state = await measured();
      final good = state.clock.offsetUs;
      backend.error = const SyncException(SyncFailure.timeout);
      await state.sync(force: true);
      expect(state.result!.failure, SyncFailure.timeout);
      expect(state.result!.verdict, ClockVerdict.skewed);
      expect(state.clock.offsetUs, good);
      expect(state.clockFor(ClockBasis.server).offsetUs, good);
      // 언제 잰 것인지는 속이지 않습니다.
      expect(state.clock.errorAt(clock.us),
          state.clock.errorUs + driftOver(300000000));
    });

    test('겨우 두어 번 대답을 듣고 바꾸지 않는다', () async {
      final state = await measured();
      final good = state.clock.offsetUs;
      backend.bracketUs = 480000;
      await state.sync(force: true);
      expect(state.result!.failure, SyncFailure.timeout);
      expect(state.clock.offsetUs, good);
    });

    test('먼저 잰 것이 더 흐릿하면 새것으로 바꾼다', () async {
      backend
        ..serverAheadUs = ahead
        ..bracketUs = 480000;
      final state = service.stateOf(site);
      await state.sync();
      expect(state.result!.verdict, ClockVerdict.skewed);
      clock.advance(const Duration(minutes: 5));
      // 이번에도 또렷하지는 않지만 훨씬 낫습니다.
      backend.bracketUs = 130000;
      await state.sync(force: true);
      expect(state.result!.failure, isNull);
      expect(state.clock.errorUs, 65000);
    });

    test('서버의 시계가 정말 바뀌었으면 놓아준다', () async {
      final state = await measured();
      backend.serverAheadUs = 0;
      await state.sync(force: true);
      expect(state.result!.failure, isNull);
      expect(state.result!.verdict, ClockVerdict.matched);
      expect(state.clock.offsetUs, offset);
    });

    test('한 시간이 지나면 더 믿지 않는다', () async {
      final state = await measured();
      clock.advance(const Duration(minutes: 56));
      backend.error = const SyncException(SyncFailure.timeout);
      await state.sync(force: true);
      expect(state.result!.verdict, ClockVerdict.standardOnly);
      expect(state.clock.offsetUs, offset);
    });

    test('다시 잴 때는 그 자리부터 찔러 본다', () async {
      final state = await measured();
      await state.sync(force: true);
      final guesses = backend.plan!.guesses;
      expect(guesses.first.offsetUs, offset, reason: '첫 번째는 늘 표준시');
      expect(guesses.last.offsetUs, closeTo(offset + ahead, 1000));
      expect(guesses.last.weight, greaterThan(guesses.first.weight));
    });
  });

  group('더 기다릴 수 없으면', () {
    late ClockState state;

    setUp(() {
      backend
        ..serverAheadUs = 2310000
        ..gate = Completer();
      state = service.stateOf(site);
    });

    test('지금까지 잰 것으로 마무리하고 뒤늦은 결과는 버린다', () async {
      backend.hintBracketUs = 18000;
      final result = state.sync();
      await pumpEventQueue();
      expect(state.isMeasuring, isTrue);
      state.settle();
      expect((await result).verdict, ClockVerdict.skewed);
      expect(state.phase, SyncPhase.ready);
      expect(state.clock.offsetUs, offset + 2310000);

      backend
        ..serverAheadUs = 0
        ..gate!.complete();
      await pumpEventQueue();
      expect(state.phase, SyncPhase.ready);
      expect(state.clock.offsetUs, offset + 2310000);
      // 다음에는 새로 잽니다.
      await state.sync(force: true);
      expect(state.clock.offsetUs, offset);
    });

    test('쓸 만한 것이 없으면 표준시로 센다', () async {
      final result = state.sync();
      await pumpEventQueue();
      state.settle();
      expect((await result).verdict, ClockVerdict.standardOnly);
      expect((await result).failure, SyncFailure.timeout);
      expect(state.clock.offsetUs, offset);
      backend.gate!.complete();
    });

    test('표준시를 구하느라 시작도 못 했어도 끝난다', () async {
      backend.standardGate = Completer();
      final result = state.sync();
      await pumpEventQueue();
      state.settle();
      expect((await result).verdict, ClockVerdict.deviceOnly);
      expect(backend.siteCalls, 0);
      // 늦게라도 구한 표준시는 씁니다.
      backend.standardGate!.complete();
      await pumpEventQueue();
      expect(state.ownerFor(ClockBasis.auto), ClockOwner.standard);
      expect(state.clock.offsetUs, offset);
    });

    test('재고 있지 않으면 아무 일도 없다', () async {
      state
        ..settle()
        ..useDraft();
      backend.gate!.complete();
      await state.sync();
      state
        ..settle()
        ..useDraft();
      expect(state.result!.failure, isNull);
      expect(state.isDraft, isFalse);
      expect(state.clock.offsetUs, closeTo(offset + 2310000, 1000));
    });

    test('다 재기 전에도 지금까지 읽은 것으로 센다', () async {
      final result = state.sync();
      await pumpEventQueue();
      state.useDraft();
      expect(state.result, isNull, reason: '아직 읽은 것이 없다');
      expect(state.clock.offsetUs, offset);

      // 흐릿하게 읽은 것으로는 세지 않습니다.
      backend.report!(backend.hint(400000));
      expect(state.isDraft, isFalse);
      backend.report!(backend.hint(90000));
      expect(state.isDraft, isTrue);
      expect(state.isMeasuring, isTrue);
      expect(state.result!.verdict, ClockVerdict.skewed);
      expect(state.clock.offsetUs, offset + 2310000);
      expect(state.ownerFor(ClockBasis.auto), ClockOwner.server);
      expect(state.triedAtUs, isNull);

      backend
        ..serverAheadUs = 2340000
        ..gate!.complete();
      await result;
      expect(state.isDraft, isFalse);
      expect(state.clock.offsetUs, closeTo(offset + 2340000, 1000));
    });

    test('급하지 않으면 다 잴 때까지 기다린다', () async {
      final result = state.sync();
      await pumpEventQueue();
      backend.report!(backend.hint(18000));
      expect(state.result, isNull);
      expect(state.clock.offsetUs, offset);
      backend.gate!.complete();
      await result;
    });

    test('읽던 것이 캐시된 응답이었으면 표준시로 돌아간다', () async {
      state.sync().ignore();
      await pumpEventQueue();
      state.useDraft();
      backend.report!(backend.hint(18000));
      expect(state.clock.offsetUs, offset + 2310000);
      backend.report!(backend.hint(18000).discarded);
      expect(state.result, isNull);
      expect(state.clock.offsetUs, offset);
      state.settle();
      await pumpEventQueue();
      expect(state.result!.failure, SyncFailure.timeout);
    });

    test('먼저 재어 둔 것이 있으면 그것으로 센다', () async {
      backend.gate!.complete();
      await state.sync();
      backend
        ..gate = Completer()
        ..serverAheadUs = 2380000
        ..hintBracketUs = 90000;
      state.sync(force: true).ignore();
      await pumpEventQueue();
      state.useDraft();
      expect(state.isDraft, isFalse);
      expect(state.clock.offsetUs, closeTo(offset + 2310000, 1000));
      state.settle();
    });
  });

  test('두어 번 듣고 만 것으로 표준시와 같다고 하지 않는다', () async {
    backend.bracketUs = 480000;
    final state = service.stateOf(site);
    await state.sync();
    expect(state.result!.verdict, ClockVerdict.standardOnly);
    expect(state.result!.failure, SyncFailure.timeout);
    expect(state.clock.offsetUs, offset);
  });

  test('서버가 대답하지 않았으면 20초 뒤에는 다시 물어본다', () async {
    backend.error = const SyncException(SyncFailure.timeout);
    await service.sync(site);
    clock.advance(const Duration(seconds: 19));
    await service.sync(site);
    expect(backend.siteCalls, 1);
    clock.advance(const Duration(seconds: 2));
    await service.sync(site);
    expect(backend.siteCalls, 2);

    // 시각을 알려 주지 않는 서버는 자꾸 물어도 소용이 없습니다.
    backend.error = const SyncException(SyncFailure.noDate);
    await service.sync(site, force: true);
    clock.advance(const Duration(minutes: 2));
    await service.sync(site);
    expect(backend.siteCalls, 3);
  });

  test('또렷한 표준시를 흐릿한 것으로 바꾸지 않는다', () async {
    await service.standard();
    backend.standardErrorUs = 350000;
    clock.advance(const Duration(minutes: 6));
    final kept = await service.standard();
    expect(kept!.clock.errorUs, 2600);

    // 몇 시간이 지나 흐릿해졌으면 새것이 낫습니다.
    clock.advance(const Duration(hours: 3));
    expect((await service.standard())!.clock.errorUs, 350000);
  });

  test('오래 끊겨 있었으면 표준시 대신 기기 시계를 쓴다', () async {
    final alone = ClockService(
        backend: backend,
        clock: clock,
        wallUs: () => clock.us + offset + backend.deviceAheadUs);
    await alone.standard();
    backend.online = false;
    clock.advance(const Duration(hours: 6));
    expect(alone.bestGuess().offsetUs, offset);
    clock.advance(const Duration(hours: 1));
    expect(alone.bestGuess().offsetUs, offset + backend.deviceAheadUs);
    expect(alone.stateOf(site).ownerFor(ClockBasis.auto), ClockOwner.device);
  });

  group('잠들면 멈추는 시계(웹)', () {
    late NappingClock browser;
    late _Backend web;
    late ClockService napping;

    /// 기기가 잠든 동안 흐른 시간. 벽시계만 압니다.
    late int asleepUs;

    setUp(() {
      asleepUs = 0;
      browser = NappingClock(1000000);
      web = _Backend(browser, offset);
      napping = ClockService(
        backend: web,
        clock: browser,
        wallUs: () => browser.us + offset + asleepUs - 40000,
      );
    });

    void sleep(Duration d) {
      asleepUs += d.inMicroseconds;
      // 깨어난 뒤에 재면 단조 시계와의 차이가 그만큼 벌어져 있습니다.
      web.extraUs = asleepUs;
    }

    test('깨어나면 재어 둔 것을 버리고 다시 잰다', () async {
      final state = napping.stateOf(site);
      await state.sync();
      napping.dropIfSlept();
      expect(napping.nights, 0);
      sleep(const Duration(minutes: 3));
      napping.dropIfSlept();
      expect(napping.nights, 1);
      expect(state.result, isNull);
      expect(state.clock.offsetUs, offset + asleepUs - 40000,
          reason: '다시 잴 때까지는 기기 시계');
      napping.dropIfSlept();
      expect(napping.nights, 1);
      await state.sync();
      expect(state.clock.offsetUs, offset + asleepUs);
    });

    test('재는 사이에 잠들었으면 처음부터 다시 잰다', () async {
      final state = napping.stateOf(site);
      await napping.standard();
      web.during = () {
        web.during = null;
        sleep(const Duration(seconds: 40));
      };
      await state.sync();
      expect(web.siteCalls, 2);
      expect(state.clock.offsetUs, offset + asleepUs);
    });

    test('자는 사이에 그만두라고 했던 것도 깨어나면 끝까지 잰다', () async {
      final state = napping.stateOf(site);
      await napping.standard();
      web.during = () {
        web.during = null;
        state.settle();
        sleep(const Duration(minutes: 2));
      };
      await state.sync();
      expect(web.siteCalls, 2);
      expect(state.result!.failure, isNull);
      expect(state.clock.offsetUs, offset + asleepUs);
    });

    test('끊긴 연결을 기다리지 않고 바로 다시 재고, 뒤늦은 소식은 흘려듣는다', () async {
      final state = napping.stateOf(site);
      await napping.standard();
      web
        ..gate = Completer()
        ..hintBracketUs = 18000;
      final result = state.sync();
      await pumpEventQueue();
      final late = web.report!;

      web.gate = Completer();
      sleep(const Duration(seconds: 40));
      napping.dropIfSlept();
      await pumpEventQueue();
      expect(web.plan, isNotNull);
      expect(web.report, isNot(same(late)), reason: '처음 것은 아직 답이 없다');
      expect(state.progress!.requests, 5);

      const stale = SyncProgress(requests: 11, errorUs: 7000, rttUs: 1);
      late(stale);
      expect(state.progress!.requests, 5);
      web.gate!.complete();
      await result;
      expect(state.clock.offsetUs, offset + asleepUs);
      late(stale);
      expect(state.phase, SyncPhase.ready);
    });

    test('폰의 시계가 고쳐진 것으로는 버리지 않는다', () async {
      await napping.standard();
      for (final fixed in const [120000, -900000, -3600000000]) {
        asleepUs += fixed;
        napping.dropIfSlept();
        expect(napping.nights, 0, reason: '$fixed');
      }
    });
  });

  test('잠들어도 가는 시계에서는 벽시계가 바뀌어도 그대로 센다', () async {
    var wallUs = offset;
    final steady = ClockService(
        backend: backend, clock: clock, wallUs: () => clock.us + wallUs);
    await steady.standard();
    wallUs += 3600000000;
    steady.dropIfSlept();
    expect(steady.standardNowUs(), clock.us + offset);
  });
}
