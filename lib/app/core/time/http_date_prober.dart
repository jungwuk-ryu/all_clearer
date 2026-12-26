import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'boundary_estimator.dart';
import 'boundary_sampler.dart';
import 'monotonic_clock.dart';

/// `dart:io`로 HEAD 요청을 보내 서버의 `Date`를 읽습니다. (Android·iOS·데스크톱)
///
/// * 본문이 없는 HEAD를 쓰고, 연결 하나를 계속 재사용하며, 한 번에 하나씩만
///   보냅니다. 측정 한 번에 드는 요청은 열 번 남짓이라 웹페이지 하나를 여는 것보다
///   훨씬 가볍습니다.
/// * 상태 코드는 따지지 않습니다. 302든 403이든 `Date`만 있으면 시계로 충분합니다.
class HttpDateProber implements DateProber {
  HttpDateProber({
    required this.host,
    required this.path,
    required this.clock,
    this.port,
    this.secure = true,
    this.timeout = const Duration(seconds: 4),
    HttpClient Function()? clientFactory,
  }) : _client = (clientFactory ?? HttpClient.new)() {
    _client
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 15)
      ..maxConnectionsPerHost = 1
      ..autoUncompress = false
      ..userAgent = 'AllClearer/2 (clock check)';
  }

  final String host;
  final int? port;
  final String path;
  final bool secure;
  final MonotonicClock clock;
  final Duration timeout;

  final HttpClient _client;
  final Random _random = Random();
  HttpClientRequest? _next;

  Uri get _uri => Uri(
        scheme: secure ? 'https' : 'http',
        host: host,
        port: port,
        path: path,
        query: '_=${_random.nextInt(1 << 31).toRadixString(36)}',
      );

  @override
  Future<void> prepare() async {
    if (_next != null) return;
    try {
      final request = await _client.openUrl('HEAD', _uri).timeout(timeout);
      request
        ..followRedirects = false
        ..persistentConnection = true;
      request.headers
        ..set(HttpHeaders.cacheControlHeader, 'no-cache')
        ..set(HttpHeaders.acceptHeader, '*/*')
        ..removeAll(HttpHeaders.acceptEncodingHeader);
      _next = request;
    } on SocketException catch (e) {
      throw SyncException(SyncFailure.offline, e.message);
    } on TimeoutException {
      throw const SyncException(SyncFailure.timeout);
    } on HandshakeException catch (e) {
      throw SyncException(SyncFailure.other, e.message);
    } on HttpException catch (e) {
      throw SyncException(SyncFailure.other, e.message);
    }
  }

  @override
  Future<DateProbe> send(int sendAtUs) async {
    if (_next == null) await prepare();
    final request = _next!;
    _next = null;

    // 타이머는 1ms 단위라 조금 일찍 깨어나고, 남은 시간은 시계를 보며 맞춥니다.
    final early = sendAtUs - clock.nowUs() - 1800;
    if (early > 0) await Future<void>.delayed(Duration(microseconds: early));
    while (clock.nowUs() < sendAtUs) {}

    try {
      final sentUs = clock.nowUs();
      final response = await request.close().timeout(timeout);
      final receivedUs = clock.nowUs();
      final date = response.headers.value(HttpHeaders.dateHeader);
      final age = int.tryParse(
              response.headers.value(HttpHeaders.ageHeader)?.trim() ?? '') ??
          0;
      unawaited(response.drain<void>().catchError((_) {}));
      if (date == null) throw const SyncException(SyncFailure.noDate);
      if (age > 0) throw const SyncException(SyncFailure.staleDate);
      return DateProbe(
        sentUs: sentUs,
        receivedUs: receivedUs,
        dateUs: HttpDate.parse(date).microsecondsSinceEpoch,
      );
    } on SyncException {
      rethrow;
    } on TimeoutException {
      request.abort();
      throw const SyncException(SyncFailure.timeout);
    } on SocketException catch (e) {
      throw SyncException(SyncFailure.offline, e.message);
    } on HttpException catch (e) {
      throw SyncException(SyncFailure.other, e.message);
    } on FormatException {
      throw const SyncException(SyncFailure.noDate);
    }
  }

  void close() {
    _next?.abort();
    _next = null;
    _client.close(force: true);
  }
}

/// TCP 연결에 걸리는 시간으로 순수한 네트워크 왕복을 잽니다.
///
/// HTTP 왕복에는 서버가 응답을 만드는 시간이 섞여 있어서, 둘을 구분하려면 서버
/// 프로그램을 거치지 않는 측정이 하나 필요합니다.
Future<int?> measureTcpRtt(
  String host, {
  required MonotonicClock clock,
  int port = 443,
  int samples = 2,
  Duration timeout = const Duration(seconds: 2),
}) async {
  try {
    final addresses = await InternetAddress.lookup(host).timeout(timeout);
    if (addresses.isEmpty) return null;
    int? best;
    for (var i = 0; i < samples; i++) {
      final start = clock.nowUs();
      final socket = await RawSocket.connect(addresses.first, port,
          timeout: timeout);
      final elapsed = clock.nowUs() - start;
      await socket.close();
      if (best == null || elapsed < best) best = elapsed;
    }
    return best;
  } catch (_) {
    return null;
  }
}
