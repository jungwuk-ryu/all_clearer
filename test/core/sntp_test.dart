import 'dart:io';
import 'dart:typed_data';

import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:allclearer/app/core/time/sntp_client_io.dart';
import 'package:allclearer/app/core/time/sntp_packet.dart';
import 'package:allclearer/app/core/time/sync_backend_io.dart';
import 'package:flutter_test/flutter_test.dart';

/// epoch µs를 NTP 시각 두 칸으로 적습니다.
void writeNtp(ByteData data, int offset, int epochUs) {
  final seconds = epochUs ~/ 1000000 + 2208988800;
  final fraction = ((epochUs % 1000000) / 1000000 * 4294967296).floor();
  data
    ..setUint32(offset, seconds & 0xffffffff)
    ..setUint32(offset + 4, fraction);
}

Uint8List reply(
  Uint8List request, {
  required int receivedUs,
  required int sentUs,
  int stratum = 1,
}) {
  final out = Uint8List(48);
  final data = ByteData.sublistView(out);
  out[0] = 0x24;
  out[1] = stratum;
  data.setUint32(8, 66); // root dispersion ≈ 1ms
  out.setRange(24, 32, request, 40);
  writeNtp(data, 32, receivedUs);
  writeNtp(data, 40, sentUs);
  return out;
}

void main() {
  const epoch = 1798285707123456;

  test('네 시각으로 오프셋과 지연을 구한다', () {
    final request = buildSntpRequest(1, 2);
    // 가는 길 10ms, 서버 처리 1ms, 오는 길 10ms. 단조 시계는 5초부터.
    final sample = parseSntpResponse(
      reply(request, receivedUs: epoch + 10000, sentUs: epoch + 11000),
      nonceHigh: 1,
      nonceLow: 2,
      sentUs: 5000000,
      receivedUs: 5021000,
    )!;
    expect(sample.offsetUs, closeTo(epoch - 5000000, 2));
    expect(sample.delayUs, closeTo(20000, 2));
    expect(sample.errorUs, inInclusiveRange(10000, 12500));
  });

  test('다른 요청의 대답이나 망가진 패킷은 버린다', () {
    final request = buildSntpRequest(1, 2);
    final good = reply(request, receivedUs: epoch, sentUs: epoch);
    SntpSample? parse(Uint8List p, {int high = 1}) => parseSntpResponse(p,
        nonceHigh: high, nonceLow: 2, sentUs: 0, receivedUs: 1000);
    expect(parse(good), isNotNull);
    expect(parse(good, high: 9), isNull);
    expect(parse(Uint8List(20)), isNull);
    expect(
        parse(reply(request, receivedUs: epoch, sentUs: epoch, stratum: 0)),
        isNull);
  });

  test('2036년 이후의 NTP 시각도 읽는다', () {
    final future = DateTime.utc(2040, 5, 1).microsecondsSinceEpoch;
    final sample = parseSntpResponse(
      reply(buildSntpRequest(1, 2), receivedUs: future, sentUs: future),
      nonceHigh: 1,
      nonceLow: 2,
      sentUs: 0,
      receivedUs: 0,
    )!;
    expect(sample.offsetUs, closeTo(future, 2));
  });

  test('여러 서버의 의견을 모으고 혼자 틀린 서버는 무시한다', () {
    SntpSample at(int offset, int error) => SntpSample(
        offsetUs: offset, delayUs: error * 2, errorUs: error, stratum: 1);
    final fix = standardFrom([
      at(epoch, 6000),
      at(epoch + 2000, 9000),
      at(epoch - 1000, 12000),
      at(epoch + 3000000, 5000),
    ], measuredAtUs: 0)!;
    expect(fix.servers, 4);
    expect(fix.agreed, 3);
    expect(fix.clock.offsetUs, closeTo(epoch, 3000));
    expect(fix.clock.errorUs, lessThan(7000));
  });

  test('실제 UDP 소켓으로 물어보고 가장 빠른 대답을 고른다', () async {
    const ahead = 1234567;
    final server =
        await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    var asked = 0;
    final subscription = server.listen((event) async {
      if (event != RawSocketEvent.read) return;
      final packet = server.receive();
      if (packet == null) return;
      final slow = asked++ == 0;
      if (slow) await Future<void>.delayed(const Duration(milliseconds: 60));
      final now = DateTime.now().microsecondsSinceEpoch + ahead;
      server.send(reply(packet.data, receivedUs: now, sentUs: now),
          packet.address, packet.port);
    });
    final clock = MonotonicClock.instance;
    final sample =
        await querySntp('127.0.0.1', clock: clock, port: server.port);
    final expected =
        DateTime.now().microsecondsSinceEpoch + ahead - clock.nowUs();
    await subscription.cancel();
    server.close();
    expect(asked, 3);
    expect(sample!.delayUs, lessThan(30000));
    expect(sample.offsetUs, closeTo(expected, 6000));
  });

  test('대답이 없으면 빨리 포기한다', () async {
    final silent =
        await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sample = await querySntp(
      '127.0.0.1',
      clock: MonotonicClock.instance,
      port: silent.port,
      timeout: const Duration(milliseconds: 80),
    );
    silent.close();
    expect(sample, isNull);
  });
}
