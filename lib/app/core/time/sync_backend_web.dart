import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../privates/firebase_function_helper.dart';
import 'boundary_estimator.dart';
import 'boundary_sampler.dart';
import 'clock_fix.dart';
import 'http_date.dart';
import 'monotonic_clock.dart';
import 'sync_backend.dart';
import 'sync_types.dart';
import 'time_source.dart';

SyncBackend createSyncBackend() => WebSyncBackend();

/// 웹 브라우저는 다른 사이트의 `Date` 헤더를 읽을 수 없습니다(CORS). 그래서 서울에
/// 있는 중계 함수(`functions/index.js`)가 대신 측정하고, 브라우저는 중계 함수의
/// 시계(구글이 관리하는 표준시)에 자신을 맞춥니다.
///
/// `서버 시각 = 단조 시계 + (중계 − 단조) + (서버 − 중계)`
class WebSyncBackend implements SyncBackend {
  WebSyncBackend({http.Client? client, String? endpoint})
      : _client = client ?? http.Client(),
        _endpoint = Uri.parse(endpoint ?? FirebaseFunctionHelper().baseUrl);

  final http.Client _client;
  final Uri _endpoint;
  final MonotonicClock _clock = MonotonicClock.instance;

  static const _timeout = Duration(seconds: 20);

  Uri _call(Map<String, String> query) => _endpoint.replace(
        queryParameters: {..._endpoint.queryParameters, ...query, 'v': '2'},
      );

  /// 중계 함수는 한 줄에 하나씩 JSON을 보냅니다. 재는 동안의 상황이 먼저 오고
  /// ([onProgress]), 마지막 줄이 결과입니다. [enough]가 끝나면 듣다가도 그만둡니다.
  Future<_Reply> _get(
    Map<String, String> query, {
    void Function(Map<String, dynamic> progress)? onProgress,
    Future<void>? enough,
  }) async {
    try {
      final sent = _clock.nowUs();
      final response = await _client
          .send(http.AbortableRequest('GET', _call(query), abortTrigger: enough))
          .timeout(_timeout);
      final received = _clock.nowUs();
      if (response.statusCode != 200) {
        throw await _failureOf(response);
      }
      Map<String, dynamic>? last;
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(_timeout);
      await for (final line in lines) {
        if (line.trim().isEmpty) continue;
        if (last != null) onProgress?.call(last);
        last = jsonDecode(line) as Map<String, dynamic>;
      }
      if (last == null) {
        throw const SyncException(SyncFailure.other, 'empty');
      }
      if (last['error'] case final String reason) {
        throw SyncException(_reasons[reason] ?? SyncFailure.other, reason);
      }
      return _Reply(last, sent, received);
    } on SyncException {
      rethrow;
    } on TimeoutException {
      throw const SyncException(SyncFailure.timeout);
    } on http.ClientException catch (e) {
      throw SyncException(SyncFailure.offline, e.message);
    } on FormatException catch (e) {
      throw SyncException(SyncFailure.other, e.message);
    } on TypeError {
      throw const SyncException(SyncFailure.other, 'bad body');
    }
  }

  static const _reasons = {
    'noDate': SyncFailure.noDate,
    'staleDate': SyncFailure.staleDate,
    'timeout': SyncFailure.timeout,
    'offline': SyncFailure.offline,
  };

  Future<SyncException> _failureOf(http.StreamedResponse response) async {
    final status = response.statusCode;
    try {
      final body = jsonDecode(await response.stream.bytesToString());
      if (body case {'error': final String reason}) {
        return SyncException(_reasons[reason] ?? SyncFailure.other, reason);
      }
    } on FormatException {
      // 1.x 중계 함수는 실패한 이유를 글로 적습니다.
    }
    return SyncException(
        status == 404 ? SyncFailure.noDate : SyncFailure.other, 'HTTP $status');
  }

  @override
  Future<SiteMeasurement> measureSite(
    SiteSource site, {
    SamplingPlan plan = const SamplingPlan(),
    void Function(SyncProgress progress)? onProgress,
    Future<void>? enough,
  }) async {
    // 중계 함수가 재는 동안 그 함수의 시계에 맞춰 둡니다. 그래야 중간 결과도 읽을 수
    // 있습니다.
    Future<_RelayClock>? syncing;
    _RelayClock? relay;
    final steps = <num>[];
    final reply = await _get(
      {'url': '${site.uri}'},
      onProgress: (p) {
        if (syncing == null) {
          (syncing = _relayClock()).then((clock) => relay = clock).ignore();
        }
        steps.add(p['errorMs'] as num? ?? 0);
        final clock = relay;
        onProgress?.call(SyncProgress(
          requests: (p['requests'] as num?)?.toInt() ?? 0,
          errorUs: _us(p['errorMs']),
          rttUs: _us(p['rttMs']),
          // 믿을 만한 것을 읽기 전에는 결과를 싣지 않고 보냅니다.
          soFar: clock == null || p['readings'] is! List
              ? null
              : _read({...p, 'steps': steps}, clock),
        ));
      },
      enough: enough,
    );
    final readings = reply.body['readings'];
    if (readings is! List || readings.isEmpty) {
      // 아직 새로 배포하지 않은 1.x 중계 함수는 Date 문자열만 돌려줍니다. 정밀도는
      // 떨어지지만 같은 알고리즘을 여기서 돌립니다.
      return _measureThroughLegacyRelay(site, plan, onProgress, enough);
    }
    return _read(reply.body, await (syncing ?? _relayClock()));
  }

  static int _us(Object? ms) => ((ms as num? ?? 0) * 1000).round();

  /// 중계 함수의 시계로 적힌 결과를 이 기기의 단조 시계로 옮깁니다.
  SiteMeasurement _read(Map<String, dynamic> body, _RelayClock relay) {
    final converted = [
      for (final r in (body['readings'] as List).cast<Map<String, dynamic>>())
        ServerReading(
          offsetUs: relay.fix.offsetUs + _us(r['offsetMs']),
          errorUs: relay.fix.errorUs + _us(r['errorMs']),
          maxErrorUs: relay.fix.errorUs + _us(r['maxErrorMs']),
          bracketUs: _us(r['bracketMs']),
          requests: (r['samples'] as num?)?.toInt() ?? 1,
        ),
    ];
    final steps = [
      for (final s in body['steps'] as List? ?? const [])
        relay.fix.errorUs + _us(s),
    ];
    return SiteMeasurement(
      readings: converted,
      measuredAtUs: _clock.nowUs(),
      // 브라우저에서 예매처까지의 실제 길은 잴 수 없어, 역시 서울에 있는 중계
      // 함수까지의 길로 어림합니다.
      networkRttUs: relay.delayUs,
      httpRttUs: relay.medianDelayUs,
      jitterUs: relay.jitterUs,
      agreement: (body['agreement'] as num?)?.toDouble() ?? 1,
      steps: steps.isEmpty ? [converted.first.errorUs] : steps,
    );
  }

  Future<SiteMeasurement> _measureThroughLegacyRelay(
    SiteSource site,
    SamplingPlan plan,
    void Function(SyncProgress progress)? onProgress,
    Future<void>? enough,
  ) async {
    final steps = <int>[];
    SiteMeasurement summary(BoundaryEstimate e) => SiteMeasurement(
          readings: [ServerReading.of(e)],
          measuredAtUs: _clock.nowUs(),
          // 중계를 거친 왕복은 실제 예매 요청의 길이가 아니므로 흔한 값을 씁니다.
          networkRttUs: 30000,
          httpRttUs: e.minRttUs,
          jitterUs: math.min(e.jitterUs, 15000),
          agreement: e.agreement,
          steps: [...steps],
        );
    final estimator = await sampleBoundary(
      clock: _clock,
      prober: _LegacyRelayProber(this, site, _clock),
      plan: plan.copyWith(maxProbes: 9, targetUs: 40000, evidenceUs: 120000),
      enough: enough,
      onProgress: (e) {
        final now = e.estimate();
        if (now == null) return;
        steps.add(now.errorUs);
        onProgress?.call(SyncProgress(
          requests: e.probes.length,
          errorUs: now.errorUs,
          rttUs: now.minRttUs,
          soFar: e.hasTicked ? summary(now) : null,
        ));
      },
    );
    return summary(estimator.estimate()!);
  }

  /// 중계 함수의 시계(구글이 관리하는 표준시)에 맞춥니다.
  Future<_RelayClock> _relayClock({int samples = 5}) async {
    final pings = <({int delay, int offset})>[];
    // 첫 번째는 연결을 여는 데 쓰고 버립니다.
    await _get({'ping': '1'});
    for (var i = 0; i < samples; i++) {
      final reply = await _get({'ping': '1'});
      final received = reply.number('receivedAt');
      final sent = reply.number('sentAt');
      if (received == null || sent == null) {
        throw const SyncException(SyncFailure.other, 'legacy relay');
      }
      final receivedUs = (received * 1000).round();
      final sentUs = (sent * 1000).round();
      final delay = math.max(
          0, (reply.receivedUs - reply.sentUs) - (sentUs - receivedUs));
      pings.add((
        delay: delay,
        offset: ((receivedUs - reply.sentUs) + (sentUs - reply.receivedUs)) ~/ 2,
      ));
    }
    // 가장 빨리 다녀온 것이 길에서 덜 밀렸으므로 가장 정확합니다.
    pings.sort((a, b) => a.delay.compareTo(b.delay));
    final best = pings.first;
    final median = pings[pings.length ~/ 2].delay;
    return _RelayClock(
      ClockFix(
        offsetUs: best.offset,
        errorUs: best.delay ~/ 2 + 1000,
        measuredAtUs: _clock.nowUs(),
      ),
      delayUs: best.delay,
      medianDelayUs: median,
      jitterUs: median - best.delay,
    );
  }

  @override
  Future<StandardMeasurement?> measureStandard() async {
    try {
      final relay = await _relayClock();
      return StandardMeasurement(
        clock: relay.fix,
        via: StandardVia.relay,
        servers: 1,
        agreed: 1,
      );
    } on SyncException {
      // 중계 함수가 없거나 예전 버전이면, 이 앱을 내려준 서버의 Date로 맞춥니다.
    }
    try {
      final estimator = await sampleBoundary(
        clock: _clock,
        prober: _SameOriginProber(_client, _clock),
        plan: const SamplingPlan(maxProbes: 10, targetUs: 15000),
      );
      final e = estimator.estimate()!;
      return StandardMeasurement(
        clock: ClockFix(
          offsetUs: e.clockOffsetUs,
          errorUs: e.errorUs,
          measuredAtUs: _clock.nowUs(),
        ),
        via: StandardVia.https,
        servers: 1,
        agreed: 1,
      );
    } on SyncException {
      return null;
    }
  }
}

class _Reply {
  const _Reply(this.body, this.sentUs, this.receivedUs);

  final Map<String, dynamic> body;
  final int sentUs;
  final int receivedUs;

  double? number(String key) => (body[key] as num?)?.toDouble();
}

class _RelayClock {
  const _RelayClock(
    this.fix, {
    required this.delayUs,
    required this.medianDelayUs,
    required this.jitterUs,
  });

  final ClockFix fix;
  final int delayUs;
  final int medianDelayUs;
  final int jitterUs;
}

class _LegacyRelayProber implements DateProber {
  _LegacyRelayProber(this._backend, this._site, this._clock);

  final WebSyncBackend _backend;
  final SiteSource _site;
  final MonotonicClock _clock;

  @override
  Future<void> prepare() async {}

  @override
  Future<DateProbe> send(int sendAtUs) async {
    await _waitUntil(_clock, sendAtUs);
    final reply = await _backend._get({'url': '${_site.uri}'});
    final date = parseHttpDate(reply.body['serverTime'] as String?);
    if (date == null) throw const SyncException(SyncFailure.noDate);
    return DateProbe(
      sentUs: reply.sentUs,
      receivedUs: reply.receivedUs,
      dateUs: date.microsecondsSinceEpoch,
    );
  }
}

/// 같은 출처의 응답은 `Date` 헤더를 읽을 수 있습니다.
class _SameOriginProber implements DateProber {
  _SameOriginProber(this._client, this._clock);

  final http.Client _client;
  final MonotonicClock _clock;

  @override
  Future<void> prepare() async {}

  @override
  Future<DateProbe> send(int sendAtUs) async {
    await _waitUntil(_clock, sendAtUs);
    try {
      final sent = _clock.nowUs();
      final response = await _client
          .head(Uri.base.resolve('favicon.png?_=$sent'))
          .timeout(const Duration(seconds: 4));
      final received = _clock.nowUs();
      final date = parseHttpDate(response.headers['date']);
      if (date == null) throw const SyncException(SyncFailure.noDate);
      return DateProbe(
        sentUs: sent,
        receivedUs: received,
        dateUs: date.microsecondsSinceEpoch,
      );
    } on SyncException {
      rethrow;
    } on TimeoutException {
      throw const SyncException(SyncFailure.timeout);
    } on http.ClientException catch (e) {
      throw SyncException(SyncFailure.offline, e.message);
    }
  }
}

Future<void> _waitUntil(MonotonicClock clock, int atUs) async {
  final early = atUs - clock.nowUs();
  if (early > 0) await Future<void>.delayed(Duration(microseconds: early));
}
