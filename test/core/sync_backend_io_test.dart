import 'dart:io';

import 'package:allclearer/app/core/time/boundary_estimator.dart';
import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/core/time/clock_fix.dart';
import 'package:allclearer/app/core/time/clock_service.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:allclearer/app/core/time/monotonic_clock_ffi.dart';
import 'package:allclearer/app/core/time/sync_backend_io.dart';
import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:flutter_test/flutter_test.dart';

/// 실제 소켓으로 응답하는 로컬 서버. 시계를 마음대로 어긋나게 할 수 있습니다.
class ClockServer {
  ClockServer._(this._server);

  static Future<ClockServer> start({
    required int Function(HttpRequest request) aheadUs,
    void Function(HttpRequest request, HttpResponse response)? customize,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.autoCompress = false;
    final self = ClockServer._(server);
    server.listen((request) {
      self.requests++;
      self.paths.add(request.uri.path);
      final now = DateTime.now().toUtc().microsecondsSinceEpoch;
      final shown = now + aheadUs(request);
      request.response.headers.set(
        'date',
        HttpDate.format(DateTime.fromMicrosecondsSinceEpoch(
            shown ~/ 1000000 * 1000000,
            isUtc: true)),
      );
      customize?.call(request, request.response);
      request.response.close();
    });
    return self;
  }

  final HttpServer _server;
  int requests = 0;
  final Set<String> paths = {};

  SiteSource get source =>
      SiteSource('127.0.0.1', port: _server.port, secure: false);

  Future<void> stop() => _server.close(force: true);
}

int wallOffset() =>
    DateTime.now().microsecondsSinceEpoch - MonotonicClock.instance.nowUs();

StandardMeasurement standardNow() => StandardMeasurement(
      clock: ClockFix(
        offsetUs: wallOffset(),
        errorUs: 2000,
        measuredAtUs: MonotonicClock.instance.nowUs(),
      ),
      via: StandardVia.ntp,
      servers: 4,
      agreed: 4,
    );

SamplingPlan planWith(StandardMeasurement standard) =>
    SamplingPlan(targetUs: 16000, guesses: [
      ClockGuess(offsetUs: standard.clock.offsetUs, errorUs: 2000),
    ]);

/// 서버는 진짜로 재고, 표준시는 이미 아는 것으로 칩니다.
class _KnownStandard extends IoSyncBackend {
  _KnownStandard(this.known);

  final StandardMeasurement known;

  @override
  Future<StandardMeasurement?> measureStandard() async => known;
}

void main() {
  final backend = IoSyncBackend();

  test('단조 시계는 앞으로만 간다', () {
    final clock = MonotonicClock.instance;
    var last = clock.nowUs();
    for (var i = 0; i < 1000; i++) {
      final now = clock.nowUs();
      expect(now, greaterThanOrEqualTo(last));
      last = now;
    }
    expect(clock.isNative, isTrue);
  });

  test('진짜 HTTP 서버의 어긋난 시계를 몇 ms 안으로 찾아낸다', () async {
    const ahead = 3217000;
    final server = await ClockServer.start(aheadUs: (_) => ahead);
    addTearDown(server.stop);
    final progress = <int>[];
    final measured = await backend.measureSite(
      server.source,
      onProgress: (p) => progress.add(p.errorUs),
    );
    final error =
        measured.readings.single.offsetUs - (wallOffset() + ahead);
    expect(error.abs(), lessThan(8000));
    expect(progress.first, greaterThan(progress.last));
    expect(server.requests, lessThanOrEqualTo(14));
    expect(measured.networkRttUs, lessThan(20000));
  });

  test('isolate마다 따로 가는 시계로도 바르게 잰다', () async {
    // FFI를 쓸 수 없는 곳의 시계는 만든 때가 0이라, 다른 isolate에서 만들면 값이
    // 다릅니다.
    final clock = StopwatchClock();
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final server = await ClockServer.start(aheadUs: (_) => 0);
    addTearDown(server.stop);
    final measured =
        await IoSyncBackend(clock: clock).measureSite(server.source);
    final truth = DateTime.now().microsecondsSinceEpoch - clock.nowUs();
    expect((measured.readings.single.offsetUs - truth).abs(), lessThan(8000));
    expect(measured.readings.single.isSharp, isTrue);
  });

  test('윈도우의 카운터는 오래 켜 두어도 넘치지 않는다', () {
    const hz = 10000000;
    expect(ticksToUs(12345678, hz), 1234567);
    // 3년 동안 켜 둔 컴퓨터.
    const ticks = 3 * 365 * 86400 * hz + 7;
    expect(ticksToUs(ticks, hz), 3 * 365 * 86400 * 1000000);
    expect(ticksToUs(2441406 * 5 + 1, 2441406), 5000000);
  });

  test('어긋난 것을 이미 아는 서버는 한 번만 확인하고 끝낸다', () async {
    const ahead = 3217000;
    final server = await ClockServer.start(aheadUs: (_) => ahead);
    addTearDown(server.stop);
    final standard = standardNow();
    final measured = await backend.measureSite(
      server.source,
      plan: SamplingPlan.refresh(guesses: [
        ClockGuess(
            offsetUs: standard.clock.offsetUs, errorUs: 2000, weight: .25),
        ClockGuess(
            offsetUs: standard.clock.offsetUs + ahead - 3000,
            errorUs: 6000,
            weight: .6),
      ]),
    );
    final result = judgeClock(server.source, measured, standard);
    expect(measured.readings, hasLength(1));
    expect(server.requests, lessThanOrEqualTo(8));
    expect(result.verdict, ClockVerdict.skewed);
    expect((result.clock.offsetUs - standard.clock.offsetUs - ahead).abs(),
        lessThan(8000));
  });

  test('표준시와 맞는 서버는 몇 번만 묻고 끝낸다', () async {
    final server = await ClockServer.start(aheadUs: (_) => 0);
    addTearDown(server.stop);
    final standard = standardNow();
    final measured =
        await backend.measureSite(server.source, plan: planWith(standard));
    final result = judgeClock(server.source, measured, standard);
    expect(result.verdict, ClockVerdict.matched);
    expect(measured.readings, hasLength(1));
    expect(server.requests, lessThanOrEqualTo(8));
    expect(server.paths, {'/favicon.ico'});
  });

  test('그만두라고 하면 지금까지 잰 것을 남기고 더 묻지 않는다', () async {
    // 어긋난 서버는 연결을 바꿔 가며 두 번 더 확인하느라 오래 걸립니다.
    const ahead = 2310000;
    final server = await ClockServer.start(aheadUs: (_) => ahead);
    addTearDown(server.stop);
    final standard = standardNow();
    final service = ClockService(backend: _KnownStandard(standard));
    final state = service.stateOf(server.source);
    final result = state.sync();
    while (!(state.progress?.soFar?.middle.isSharp ?? false)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final watch = Stopwatch()..start();
    state.settle();
    final settled = await result;
    expect(watch.elapsedMilliseconds, lessThan(50));
    expect(settled.verdict, ClockVerdict.skewed);
    expect(settled.failure, isNull);
    expect((settled.clock.offsetUs - standard.clock.offsetUs - ahead).abs(),
        lessThan(60000));
    expect(settled.site!.steps, isNotEmpty);

    await Future<void>.delayed(const Duration(milliseconds: 100));
    final asked = server.requests;
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    expect(server.requests, asked);
  });

  test('캐시된 경로에서 읽은 것은 도중에도 내놓지 않는다', () async {
    final server = await ClockServer.start(
        aheadUs: (r) => r.uri.path == '/' ? 0 : -3600000000,
        customize: (request, response) {
          if (request.uri.path == '/') return;
          response.headers.set('date', 'Mon, 21 Dec 2026 11:00:00 GMT');
        });
    addTearDown(server.stop);
    final seen = <SyncProgress>[];
    final measured =
        await backend.measureSite(server.source, onProgress: seen.add);
    expect(server.paths, {'/favicon.ico', '/'});
    expect((measured.readings.single.offsetUs - wallOffset()).abs(),
        lessThan(8000));
    for (final p in seen) {
      if (p.soFar?.middle case final read?) {
        expect((read.offsetUs - wallOffset()).abs(), lessThan(1000000));
      }
    }
    expect(seen.first.soFar, isNull);
    expect(seen.last.soFar!.steps.length, lessThan(seen.length));
    // 버린 경로에 보낸 요청도 셉니다. 캐시된 것을 알아챈 마지막 하나만 빠집니다.
    expect(seen.last.requests, server.requests - 1);
  });

  test('연결마다 Date가 다르게 늦는 서버를 알아본다', () async {
    // IIS처럼 서버마다 다른 위상으로 Date를 갱신하는 상황.
    final lags = <int, int>{};
    const candidates = [-480000, -120000, -310000];
    final server = await ClockServer.start(aheadUs: (request) {
      final port = request.connectionInfo!.remotePort;
      return lags.putIfAbsent(port, () => candidates[lags.length % 3]);
    });
    addTearDown(server.stop);
    final standard = standardNow();
    final measured =
        await backend.measureSite(server.source, plan: planWith(standard));
    final result = judgeClock(server.source, measured, standard);
    expect(measured.readings, hasLength(3));
    expect(result.verdict, ClockVerdict.lagging);
    expect(result.clock.offsetUs, standard.clock.offsetUs);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('확인하던 중에 끊겨도 서버마다 시계가 다른 것은 알아본다', () async {
    final ports = <int>[];
    final server = await ClockServer.start(aheadUs: (request) {
      final port = request.connectionInfo!.remotePort;
      if (!ports.contains(port)) ports.add(port);
      // 처음 연결된 서버만 0.9초 빠릅니다.
      return ports.indexOf(port) == 0 ? 900000 : 0;
    });
    addTearDown(server.stop);
    final standard = standardNow();
    final service = ClockService(backend: _KnownStandard(standard));
    final state = service.stateOf(server.source);
    final result = state.sync();
    while ((state.progress?.soFar?.clear.length ?? 0) < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(state.isMeasuring, isTrue);
    state.settle();
    final settled = await result;
    expect(settled.failure, isNull);
    expect(settled.verdict, ClockVerdict.unstable);
    expect(settled.clock.offsetUs, standard.clock.offsetUs);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('캐시된 파비콘이면 다른 경로로 다시 잰다', () async {
    final server = await ClockServer.start(
      aheadUs: (_) => 0,
      customize: (request, response) {
        if (request.uri.path == '/favicon.ico') {
          response.headers.set('age', '4300');
        }
      },
    );
    addTearDown(server.stop);
    final standard = standardNow();
    final measured =
        await backend.measureSite(server.source, plan: planWith(standard));
    expect(server.paths, {'/favicon.ico', '/'});
    expect(judgeClock(server.source, measured, standard).verdict,
        ClockVerdict.matched);
  });

  test('Date가 없는 서버는 이유를 알려준다', () async {
    final server = await ClockServer.start(
      aheadUs: (_) => 0,
      customize: (_, response) => response.headers.removeAll('date'),
    );
    addTearDown(server.stop);
    await expectLater(
      backend.measureSite(server.source),
      throwsA(isA<SyncException>()
          .having((e) => e.reason, 'reason', SyncFailure.noDate)),
    );
  });

  test('연결할 수 없는 주소는 실패로 끝난다', () async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    await expectLater(
      backend.measureSite(SiteSource('127.0.0.1', port: port, secure: false)),
      throwsA(isA<SyncException>()
          .having((e) => e.reason, 'reason', SyncFailure.offline)),
    );
  });
}
