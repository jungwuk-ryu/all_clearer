import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'monotonic_clock.dart';
import 'sntp_packet.dart';

/// NTP 서버 한 곳에 몇 번 묻고, 왕복이 가장 짧았던 대답을 고릅니다.
///
/// 지연이 짧을수록 비대칭이 끼어들 여지가 적어서, 평균보다 최솟값이 정확합니다.
/// UDP가 막힌 네트워크이거나 서버가 대답하지 않으면 null을 돌려줍니다.
Future<SntpSample?> querySntp(
  String host, {
  required MonotonicClock clock,
  int samples = 3,
  Duration timeout = const Duration(milliseconds: 1500),
  int port = 123,
}) async {
  RawDatagramSocket? socket;
  StreamSubscription<RawSocketEvent>? subscription;
  try {
    final addresses = await InternetAddress.lookup(host).timeout(timeout);
    if (addresses.isEmpty) return null;
    final address = addresses.firstWhere(
      (a) => a.type == InternetAddressType.IPv4,
      orElse: () => addresses.first,
    );
    socket = await RawDatagramSocket.bind(
      address.type == InternetAddressType.IPv6
          ? InternetAddress.anyIPv6
          : InternetAddress.anyIPv4,
      0,
    );

    final random = Random.secure();
    SntpSample? best;
    Completer<SntpSample?>? pending;
    var high = 0;
    var low = 0;
    var sentUs = 0;
    final open = socket;
    subscription = open.listen((event) {
      if (event != RawSocketEvent.read) return;
      final receivedUs = clock.nowUs();
      final datagram = open.receive();
      if (datagram == null) return;
      final sample = parseSntpResponse(
        datagram.data,
        nonceHigh: high,
        nonceLow: low,
        sentUs: sentUs,
        receivedUs: receivedUs,
      );
      if (sample != null && pending?.isCompleted == false) {
        pending!.complete(sample);
      }
    });

    for (var i = 0; i < samples; i++) {
      high = random.nextInt(1 << 32);
      low = random.nextInt(1 << 32);
      final completer = pending = Completer<SntpSample?>();
      final packet = buildSntpRequest(high, low);
      sentUs = clock.nowUs();
      open.send(packet, address, port);
      final sample =
          await completer.future.timeout(timeout, onTimeout: () => null);
      if (sample == null) {
        // 첫 질문부터 대답이 없으면 막힌 네트워크로 보고 빨리 포기합니다.
        if (best == null) break;
        continue;
      }
      if (best == null || sample.delayUs < best.delayUs) best = sample;
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    return best;
  } catch (_) {
    return null;
  } finally {
    await subscription?.cancel();
    socket?.close();
  }
}
