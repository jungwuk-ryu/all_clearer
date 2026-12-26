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

  Future<_Reply> _get(Map<String, String> query) async {
    try {
      final sent = _clock.nowUs();
      final response = await _client.get(_call(query)).timeout(_timeout);
      final received = _clock.nowUs();
      if (response.statusCode == 404) {
        throw const SyncException(SyncFailure.noDate);
      }
      if (response.statusCode != 200) {
        throw SyncException(SyncFailure.other, 'HTTP ${response.statusCode}');
      }
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) {
        throw const SyncException(SyncFailure.other, 'bad body');
      }
      return _Reply(body, sent, received);
    } on SyncException {
      rethrow;
    } on TimeoutException {
      throw const SyncException(SyncFailure.timeout);
    } on http.ClientException catch (e) {
      throw SyncException(SyncFailure.offline, e.message);
    } on FormatException catch (e) {
      throw SyncException(SyncFailure.other, e.message);
    }
  }

  @override
  Future<SiteMeasurement> measureSite(
    SiteSource site, {
    SamplingPlan plan = const SamplingPlan(),
    void Function(SyncProgress progress)? onProgress,
  }) async {
    final reply = await _get({'url': '${site.uri}'});
    final readings = reply.body['readings'];
    if (readings is! List || readings.isEmpty) {
      // 예전 버전의 중계 함수: Date 문자열만 돌려주므로 같은 알고리즘을 여기서 돌립니다.
      return _measureThroughLegacyRelay(site, plan, onProgress);
    }
    final relay = await _relayClock();
    int us(Object? ms) => ((ms as num? ?? 0) * 1000).round();
    final converted = [
      for (final r in readings.cast<Map<String, dynamic>>())
        ServerReading(
          offsetUs: relay.fix.offsetUs + us(r['offsetMs']),
          errorUs: relay.fix.errorUs + us(r['errorMs']),
          maxErrorUs: relay.fix.errorUs + us(r['maxErrorMs']),
          requests: (r['samples'] as num?)?.toInt() ?? 1,
        ),
    ];
    final steps = [
      for (final s in reply.body['steps'] as List? ?? const [])
        relay.fix.errorUs + us(s),
    ];
    onProgress?.call(SyncProgress(
      requests: converted.fold(0, (sum, r) => sum + r.requests),
      errorUs: converted.first.errorUs,
      rttUs: relay.delayUs,
    ));
    return SiteMeasurement(
      readings: converted,
      measuredAtUs: _clock.nowUs(),
      // 브라우저에서 예매처까지의 실제 길은 잴 수 없어, 역시 서울에 있는 중계
      // 함수까지의 길로 어림합니다.
      networkRttUs: relay.delayUs,
      httpRttUs: relay.medianDelayUs,
      jitterUs: relay.jitterUs,
      agreement: reply.number('agreement') ?? 1,
      steps: steps.isEmpty ? [converted.first.errorUs] : steps,
    );
  }

  Future<SiteMeasurement> _measureThroughLegacyRelay(
    SiteSource site,
    SamplingPlan plan,
    void Function(SyncProgress progress)? onProgress,
  ) async {
    final steps = <int>[];
    final estimator = await sampleBoundary(
      clock: _clock,
      prober: _LegacyRelayProber(this, site, _clock),
      plan: plan.copyWith(maxProbes: 9, targetUs: 40000, evidenceUs: 120000),
      onProgress: (e) {
        final now = e.estimate();
        if (now == null) return;
        steps.add(now.errorUs);
        onProgress?.call(SyncProgress(
          requests: e.probes.length,
          errorUs: now.errorUs,
          rttUs: now.minRttUs,
        ));
      },
    );
    final e = estimator.estimate()!;
    return SiteMeasurement(
      readings: [
        ServerReading(
          offsetUs: e.clockOffsetUs,
          errorUs: e.errorUs,
          maxErrorUs: e.maxErrorUs,
          requests: e.samples,
        ),
      ],
      measuredAtUs: _clock.nowUs(),
      // 중계를 거친 왕복은 실제 예매 요청의 길이가 아니므로 흔한 값을 씁니다.
      networkRttUs: 30000,
      httpRttUs: e.minRttUs,
      jitterUs: math.min(e.jitterUs, 15000),
      agreement: e.agreement,
      steps: steps,
    );
  }

  /// 중계 함수의 시계(구글이 관리하는 표준시)에 맞춥니다.
  Future<_RelayClock> _relayClock({int samples = 5}) async {
    final delays = <int>[];
    int? bestOffset;
    var bestDelay = 1 << 40;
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
      delays.add(delay);
      if (delay < bestDelay) {
        bestDelay = delay;
        bestOffset =
            ((receivedUs - reply.sentUs) + (sentUs - reply.receivedUs)) ~/ 2;
      }
    }
    delays.sort();
    final median = delays[delays.length ~/ 2];
    return _RelayClock(
      ClockFix(
        offsetUs: bestOffset!,
        errorUs: bestDelay ~/ 2 + 1000,
        measuredAtUs: _clock.nowUs(),
      ),
      delayUs: bestDelay,
      medianDelayUs: median,
      jitterUs: median - delays.first,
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
