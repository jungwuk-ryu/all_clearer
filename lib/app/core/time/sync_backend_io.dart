import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'boundary_estimator.dart';
import 'boundary_sampler.dart';
import 'clock_fix.dart';
import 'http_date_prober.dart';
import 'monotonic_clock.dart';
import 'sntp_client.dart';
import 'sntp_packet.dart';
import 'sync_backend.dart';
import 'sync_types.dart';
import 'time_source.dart';

SyncBackend createSyncBackend() => IoSyncBackend();

/// 화면을 그리는 일과 섞이지 않도록 별도의 isolate에서 측정합니다. 같은 isolate라면
/// 프레임 하나가 밀릴 때마다 받은 시각이 최대 16ms씩 늦게 기록됩니다.
class IoSyncBackend implements SyncBackend {
  IoSyncBackend({
    this.clientFactory,
    bool useIsolate = true,
    MonotonicClock? clock,
  })  : _clock = clock ?? MonotonicClock.instance,
        // isolate마다 따로 가는 시계라면 거기서 잰 시각을 여기서 쓸 수 없습니다.
        _useIsolate =
            useIsolate && (clock ?? MonotonicClock.instance).isNative;

  /// 테스트에서 프록시나 인증서를 바꿔 끼우기 위한 자리.
  final HttpClient Function()? clientFactory;
  final MonotonicClock _clock;
  final bool _useIsolate;

  @override
  Future<SiteMeasurement> measureSite(
    SiteSource site, {
    SamplingPlan plan = const SamplingPlan(),
    void Function(SyncProgress progress)? onProgress,
    Future<void>? enough,
  }) async {
    if (!_useIsolate) {
      return measureSiteDirectly(site, plan, onProgress, clientFactory,
          clock: _clock, enough: enough);
    }
    final port = ReceivePort();
    final done = Completer<SiteMeasurement>();
    void fail(Object error) {
      if (!done.isCompleted) done.completeError(error);
    }

    // isolate를 띄우는 사이에 그만두라고 할 수도 있습니다.
    done.future.ignore();
    enough?.then((_) => fail(const SyncException(SyncFailure.timeout)));
    final subscription = port.listen((message) {
      switch (message) {
        case final SyncProgress progress:
          onProgress?.call(progress);
        case final SiteMeasurement result:
          if (!done.isCompleted) done.complete(result);
        case final SyncException error:
          fail(error);
        case null:
          // isolate가 결과 없이 끝남.
          fail(const SyncException(SyncFailure.other, 'isolate exited'));
        case final List<Object?> error:
          fail(SyncException(SyncFailure.other, '${error.first}'));
      }
    });
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn(
        _siteIsolate,
        _SiteJob(site, plan, clientFactory, port.sendPort),
        onError: port.sendPort,
        onExit: port.sendPort,
        debugName: 'clock-${site.host}',
      );
      return await done.future;
    } finally {
      await subscription.cancel();
      port.close();
      isolate?.kill();
    }
  }

  @override
  Future<StandardMeasurement?> measureStandard() async {
    final factory = clientFactory;
    if (!_useIsolate) return measureStandardDirectly(factory, clock: _clock);
    return Isolate.run(
      () =>
          measureStandardDirectly(factory, clock: MonotonicClock.instance),
      debugName: 'clock-standard',
    );
  }
}

class _SiteJob {
  const _SiteJob(this.site, this.plan, this.clientFactory, this.reply);

  final SiteSource site;
  final SamplingPlan plan;
  final HttpClient Function()? clientFactory;
  final SendPort reply;
}

Future<void> _siteIsolate(_SiteJob job) async {
  try {
    final result = await measureSiteDirectly(
      job.site,
      job.plan,
      job.reply.send,
      job.clientFactory,
      clock: MonotonicClock.instance,
    );
    job.reply.send(result);
  } on SyncException catch (e) {
    job.reply.send(e);
  } catch (e) {
    job.reply.send(SyncException(SyncFailure.other, '$e'));
  }
}

/// 사이트를 측정합니다.
///
/// 먼저 연결 하나로 재고, 표준시나 먼저 재어 둔 시계와 맞으면 거기서 끝냅니다. 어긋나
/// 보일 때만 연결을 새로 맺어 두 번 더 재서, 서버 한 대의 문제인지 사이트 전체의
/// 시계가 그런지 확인합니다.
Future<SiteMeasurement> measureSiteDirectly(
  SiteSource site,
  SamplingPlan plan,
  void Function(SyncProgress progress)? onProgress,
  HttpClient Function()? clientFactory, {
  required MonotonicClock clock,
  Future<void>? enough,
}) async {
  var stopped = false;
  enough?.then((_) => stopped = true);

  // 순수 네트워크 왕복은 HTTP 측정과 겹치지 않도록 먼저 잽니다.
  final networkRtt = await measureTcpRtt(
    site.host,
    port: site.port ?? (site.secure ? 443 : 80),
    clock: clock,
  );

  final readings = <ServerReading>[];
  final steps = <int>[];
  BoundaryEstimate? first;
  SyncProgress? progress;
  void report(SyncProgress next) => onProgress?.call(progress = next);

  SiteMeasurement summary(
          BoundaryEstimate first, List<ServerReading> readings) =>
      SiteMeasurement(
        readings: [...readings],
        measuredAtUs: clock.nowUs(),
        networkRttUs: networkRtt == null
            ? first.minRttUs
            : math.min(networkRtt, first.minRttUs),
        httpRttUs: first.minRttUs,
        jitterUs: first.jitterUs,
        agreement: first.agreement,
        steps: [...steps],
      );

  Future<BoundaryEstimate> measureOnce(String path, SamplingPlan plan) async {
    final prober = HttpDateProber(
      host: site.host,
      port: site.port,
      path: path,
      secure: site.secure,
      clock: clock,
      clientFactory: clientFactory,
    );
    final isFirst = first == null;
    final before = progress?.requests ?? 0;
    if (isFirst) steps.clear();
    try {
      final estimator = await sampleBoundary(
        clock: clock,
        prober: prober,
        plan: plan,
        networkRttUs: networkRtt,
        enough: enough,
        onProgress: (e) {
          final now = e.estimate();
          if (now == null) return;
          if (isFirst) steps.add(now.errorUs);
          report(SyncProgress(
            requests: before + e.probes.length,
            errorUs: now.errorUs,
            rttUs: now.minRttUs,
            // 확인하던 중에 끊겨도, 서버마다 시계가 다른지는 여기까지로 가려집니다.
            soFar: switch ([
              ...readings,
              if (e.hasTicked) ServerReading.of(now),
            ]) {
              [] => null,
              final known => summary(first ?? now, known),
            },
          ));
        },
      );
      final estimate = estimator.estimate();
      if (estimate == null) {
        throw const SyncException(SyncFailure.other, 'no estimate');
      }
      readings.add(ServerReading.of(estimate));
      return estimate;
    } finally {
      prober.close();
    }
  }

  SyncException? lastError;
  String? workingPath;
  for (final path in site.candidatePaths) {
    try {
      first = await measureOnce(path, plan);
      workingPath = path;
      break;
    } on SyncException catch (e) {
      lastError = e;
      // 경로를 바꿔서 나아질 문제가 아니면 바로 포기합니다.
      if (e.reason == SyncFailure.offline) break;
      if (progress case final last?) report(last.discarded);
    }
  }
  if (first == null || workingPath == null) {
    throw lastError ?? const SyncException(SyncFailure.other);
  }

  final standard = plan.guesses.isEmpty ? null : plan.guesses.first;
  if (standard != null) {
    // 표준시와 맞거나, 먼저 확인해 둔 어긋남 그대로인지.
    final expected = plan.guesses.any((guess) => matchesStandard(
        readings.first,
        ClockFix(
          offsetUs: guess.offsetUs,
          errorUs: guess.errorUs,
          measuredAtUs: clock.nowUs(),
        )));
    if (!expected) {
      for (var i = 0; i < 2 && !stopped; i++) {
        try {
          await measureOnce(
            workingPath,
            plan.copyWith(maxProbes: 9, targetUs: 20000, guesses: [
              // 처음 잰 값이거나, 표준시이거나, 전혀 다른 값이거나.
              ClockGuess(
                offsetUs: readings.first.offsetUs,
                errorUs: readings.first.errorUs,
                weight: .4,
              ),
              ClockGuess(
                offsetUs: standard.offsetUs,
                errorUs: standard.errorUs,
                weight: .2,
              ),
            ]),
          );
        } on SyncException {
          break;
        }
      }
    }
  }

  return summary(first, readings);
}

/// 표준시를 물어볼 곳. 한국표준과학연구원(KRISS)과 세계적인 공개 NTP 서버들입니다.
const standardServers = [
  'time.kriss.re.kr',
  'time.google.com',
  'time.cloudflare.com',
  'time.apple.com',
];

/// UDP가 막혔을 때 HTTPS `Date`로 표준시를 구할 곳.
const _httpsStandard = SiteSource('www.google.com', path: '/generate_204');

Future<StandardMeasurement?> measureStandardDirectly(
  HttpClient Function()? clientFactory, {
  required MonotonicClock clock,
}) async {
  final answers = await Future.wait([
    for (final host in standardServers) querySntp(host, clock: clock),
  ]);
  final fix = standardFrom(
    answers.whereType<SntpSample>().toList(),
    measuredAtUs: clock.nowUs(),
  );
  if (fix != null) return fix;

  try {
    final site = await measureSiteDirectly(
      _httpsStandard,
      const SamplingPlan.refresh(),
      null,
      clientFactory,
      clock: clock,
    );
    final reading = site.readings.first;
    return StandardMeasurement(
      clock: ClockFix(
        offsetUs: reading.offsetUs,
        errorUs: reading.errorUs,
        measuredAtUs: site.measuredAtUs,
      ),
      via: StandardVia.https,
      servers: 1,
      agreed: 1,
    );
  } on SyncException {
    return null;
  }
}

/// 여러 NTP 서버의 대답을 다수결로 모읍니다.
StandardMeasurement? standardFrom(
  List<SntpSample> answers, {
  required int measuredAtUs,
}) {
  final agreed = consensus([for (final a in answers) a.bounds]);
  if (agreed == null) return null;
  return StandardMeasurement(
    clock: ClockFix(
      offsetUs: agreed.interval.mid,
      errorUs: agreed.interval.width ~/ 2,
      measuredAtUs: measuredAtUs,
    ),
    via: StandardVia.ntp,
    servers: answers.length,
    agreed: agreed.votes,
  );
}
