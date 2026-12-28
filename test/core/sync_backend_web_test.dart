import 'dart:async';
import 'dart:convert';

import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:allclearer/app/core/time/sync_backend_web.dart';
import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 중계 함수의 시계는 단조 시계보다 이만큼 앞서 있습니다.
const _wallUs = 1790000000000000;
const _site = SiteSource('ticket.example.com');

/// `functions/`가 하는 대답을 흉내 냅니다.
class _Relay {
  _Relay({this.onSite, this.ping = true});

  final FutureOr<http.StreamedResponse> Function(http.BaseRequest request)?
      onSite;

  /// 1.x 중계 함수에는 시각을 묻는 기능이 없습니다.
  final bool ping;

  final asked = <Uri>[];

  late final client = MockClient.streaming((request, _) async {
    asked.add(request.url);
    final query = request.url.queryParameters;
    if (query['ping'] != null && ping) {
      final now = (MonotonicClock.instance.nowUs() + _wallUs) / 1000;
      return lines([
        {'receivedAt': now, 'sentAt': now},
      ]);
    }
    if (query['url'] != null) return onSite!(request);
    return text(400, '잘못된 쿼리입니다.');
  });

  WebSyncBackend get backend =>
      WebSyncBackend(client: client, endpoint: 'https://relay.test/time?key=1');

  static http.StreamedResponse lines(List<Object?> body) =>
      text(200, body.map((line) => '${jsonEncode(line)}\n').join());

  static http.StreamedResponse text(int status, String body) =>
      http.StreamedResponse(
        // 줄 중간에서 끊겨 와도 읽을 수 있어야 합니다.
        Stream.fromIterable([
          for (final byte in utf8.encode(body)) [byte],
        ]),
        status,
      );
}

void main() {
  test('중계 함수의 시계를 거쳐 예매처의 시계를 구한다', () async {
    final relay = _Relay(
      onSite: (_) => _Relay.lines([
        {'requests': 1, 'errorMs': 480.5, 'rttMs': 21.2},
        {'requests': 2, 'errorMs': 61, 'rttMs': 20.9},
        {
          'readings': [
            {
              'offsetMs': 3200.25,
              'errorMs': 4.5,
              'maxErrorMs': 6,
              'bracketMs': 21.5,
              'samples': 9,
            },
            {'offsetMs': 3199, 'errorMs': 5, 'maxErrorMs': 7, 'samples': 4},
          ],
          'agreement': .9,
          'steps': [480.5, 61, 4.5],
        },
      ]),
    );
    final seen = <SyncProgress>[];
    final site = await relay.backend.measureSite(_site, onProgress: seen.add);

    expect(site.readings, hasLength(2));
    expect(site.readings.first.offsetUs - _wallUs, closeTo(3200250, 3000));
    expect(site.readings.first.errorUs, greaterThanOrEqualTo(4500));
    expect(site.requests, 13);
    expect(site.agreement, .9);
    expect(site.steps, hasLength(3));
    expect([for (final p in seen) (p.requests, p.errorUs, p.rttUs)],
        [(1, 480500, 21200), (2, 61000, 20900)]);

    final first = relay.asked.first.queryParameters;
    expect(first, {
      'key': '1',
      'url': 'https://ticket.example.com',
      'v': '2',
    });
  });

  test('재는 도중에도 거기까지의 결과를 읽을 수 있다', () async {
    Map<String, Object> step(int requests, double error, double bracket) => {
          'requests': requests,
          'errorMs': error,
          'rttMs': 20,
          'readings': [
            {
              'offsetMs': 3200,
              'errorMs': error,
              'maxErrorMs': error * 2,
              'bracketMs': bracket,
              'samples': requests,
            },
          ],
        };
    final flow = StreamController<List<int>>();
    void send(Map<String, Object> line) =>
        flow.add(utf8.encode('${jsonEncode(line)}\n'));
    final relay = _Relay(onSite: (_) => http.StreamedResponse(flow.stream, 200));
    final seen = <SyncProgress>[];
    final done = relay.backend.measureSite(_site, onProgress: seen.add);

    // 앞의 줄은 다음 줄이 와야 마지막 줄이 아니라는 것을 압니다.
    send(step(1, 480, 960));
    send(step(2, 61, 120));
    await pumpEventQueue();
    expect(seen.single.soFar, isNull, reason: '중계 함수의 시계를 아직 모름');
    send(step(3, 9, 18));
    send(step(4, 5, 11));
    await pumpEventQueue();
    final soFar = seen.last.soFar!;
    expect(soFar.middle.offsetUs - _wallUs, closeTo(3200000, 3000));
    expect(soFar.middle.isSharp, isTrue);
    expect(soFar.requests, 3);
    expect(soFar.steps, hasLength(3));

    send({...step(4, 5, 11), 'agreement': 1, 'steps': [480, 61, 9, 5]});
    await flow.close();
    expect((await done).steps, hasLength(4));
    // 중계 함수의 시계는 한 번만 맞춥니다.
    expect(
        relay.asked.where((u) => u.queryParameters.containsKey('ping')).length,
        6);
  });

  test('표준시도 중계 함수에서 구한다', () async {
    final standard = await _Relay().backend.measureStandard();
    expect(standard!.via, StandardVia.relay);
    expect(standard.clock.offsetUs, closeTo(_wallUs, 3000));
    expect(standard.clock.errorUs, inInclusiveRange(1000, 50000));
  });

  test('실패한 이유를 가려낸다', () async {
    Future<SyncFailure> failure(http.StreamedResponse Function() reply) async {
      try {
        await _Relay(onSite: (_) => reply()).backend.measureSite(_site);
        return fail('실패해야 합니다');
      } on SyncException catch (e) {
        return e.reason;
      }
    }

    expect(await failure(() => _Relay.text(404, '{"error":"noDate"}')),
        SyncFailure.noDate);
    expect(await failure(() => _Relay.text(504, '{"error":"timeout"}')),
        SyncFailure.timeout);
    expect(await failure(() => _Relay.text(503, '{"error":"busy"}')),
        SyncFailure.other);
    // 재는 도중에 실패하면 이미 200으로 답한 뒤입니다.
    expect(
        await failure(() => _Relay.lines([
              {'requests': 1, 'errorMs': 480, 'rttMs': 21},
              {'error': 'staleDate'},
            ])),
        SyncFailure.staleDate);
    // 1.x 중계 함수와 엉뚱한 대답.
    expect(await failure(() => _Relay.text(404, 'date 값을 찾지 못함')),
        SyncFailure.noDate);
    expect(await failure(() => _Relay.text(200, '')), SyncFailure.other);
    expect(await failure(() => _Relay.text(200, '<html>')), SyncFailure.other);
    expect(await failure(() => _Relay.text(200, '[1]')), SyncFailure.other);
  });

  test('아직 1.x 중계 함수여도 시계를 맞춘다', () async {
    const aheadUs = 700000;
    final relay = _Relay(
      ping: false,
      onSite: (_) {
        final now = MonotonicClock.instance.nowUs() + _wallUs + aheadUs;
        return _Relay.lines([
          {'serverTime': _httpDate(now)},
        ]);
      },
    );
    final site = await relay.backend.measureSite(_site);
    final reading = site.readings.single;
    expect((reading.offsetUs - _wallUs - aheadUs).abs(),
        lessThanOrEqualTo(reading.maxErrorUs));
    expect(reading.maxErrorUs, lessThan(200000));
  });
}

String _httpDate(int epochUs) {
  final t = DateTime.fromMicrosecondsSinceEpoch(epochUs, isUtc: true);
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  String two(int n) => '$n'.padLeft(2, '0');
  return '${days[t.weekday - 1]}, ${two(t.day)} ${months[t.month - 1]} '
      '${t.year} ${two(t.hour)}:${two(t.minute)}:${two(t.second)} GMT';
}
