import 'dart:async';

import 'package:allclearer/app/core/time/boundary_sampler.dart';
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
  SamplingPlan? plan;
  int standardCalls = 0;

  @override
  Future<StandardMeasurement?> measureStandard() async {
    standardCalls++;
    return super.measureStandard();
  }

  @override
  Future<SiteMeasurement> measureSite(
    SiteSource site, {
    SamplingPlan plan = const SamplingPlan(),
    void Function(SyncProgress progress)? onProgress,
  }) async {
    this.plan = plan;
    await gate?.future;
    if (error case final e?) {
      siteCalls++;
      throw e;
    }
    return super.measureSite(site, plan: plan, onProgress: onProgress);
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
    expect(state.nowUs(), clock.us + offset + backend.deviceAheadUs);

    // 자동 시간 설정이 폰의 시계를 바로잡습니다.
    backend.deviceAheadUs = 0;
    expect(state.nowUs(), clock.us + offset);
    expect(state.nowUs(), alone.standardNowUs());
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
    final state = service.stateOf(site);
    expect(state.owner, ClockOwner.device, reason: '아무것도 모를 때');
    await service.standard();
    expect(state.owner, ClockOwner.standard, reason: '서버는 아직 재기 전');
    await state.sync();
    expect(state.owner, ClockOwner.server);
    state.basis = ClockBasis.standard;
    expect(state.owner, ClockOwner.standard);
    state.basis = ClockBasis.server;
    expect(state.owner, ClockOwner.server);

    // 서버의 표시가 늦게 바뀌는 곳에서는 표준시로 셉니다.
    backend.serverAheadUs = -400000;
    state.basis = ClockBasis.auto;
    await state.sync(force: true);
    expect(state.result!.verdict, ClockVerdict.lagging);
    expect(state.owner, ClockOwner.standard);

    expect(service.stateOf(const DeviceSource()).owner, ClockOwner.device);
    final standard = service.stateOf(const StandardSource());
    await standard.sync();
    expect(standard.owner, ClockOwner.standard);

    // 표준시도 구하지 못했다가 나중에 구하면 이름도 함께 바뀝니다.
    backend.online = false;
    final alone = ClockService(backend: backend, clock: clock);
    final lonely = alone.stateOf(site);
    await lonely.sync();
    expect(lonely.owner, ClockOwner.device);
    backend.online = true;
    await alone.standard();
    expect(lonely.owner, ClockOwner.standard);
    expect(lonely.clock.offsetUs, offset);
  });

  test('시계를 고정하면 자동 판정보다 앞선다', () async {
    backend.serverAheadUs = 3000000;
    final state = service.stateOf(site);
    await state.sync();
    expect(state.result!.verdict, ClockVerdict.skewed);
    expect(state.clock.offsetUs, closeTo(offset + 3000000, 1000));
    state.basis = ClockBasis.standard;
    expect(state.clock.offsetUs, offset);
    state.basis = ClockBasis.server;
    expect(state.clock.offsetUs, closeTo(offset + 3000000, 1000));
  });
}
