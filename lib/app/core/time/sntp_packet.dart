import 'dart:math' as math;
import 'dart:typed_data';

import 'clock_fix.dart';

/// SNTP(RFC 4330) 패킷을 만들고 해석합니다. 네트워크와 무관한 순수 계산입니다.
class SntpSample {
  const SntpSample({
    required this.offsetUs,
    required this.delayUs,
    required this.errorUs,
    required this.stratum,
  });

  /// 표준시(epoch µs) − 단조 시계.
  final int offsetUs;

  /// 네트워크 왕복 시간.
  final int delayUs;

  /// 이 측정의 오차 한계(±).
  final int errorUs;
  final int stratum;

  UsInterval get bounds => UsInterval(offsetUs - errorUs, offsetUs + errorUs);
}

/// 클라이언트 모드(3), 버전 4 요청.
///
/// 송신 시각 칸에는 기기 시각 대신 난수([nonce])를 넣습니다. 서버는 이 값을 그대로
/// 돌려주므로 위조·지연된 응답을 걸러내면서도 기기의 시계를 노출하지 않습니다.
Uint8List buildSntpRequest(int nonceHigh, int nonceLow) {
  final packet = Uint8List(48);
  packet[0] = 0x23;
  ByteData.sublistView(packet)
    ..setUint32(40, nonceHigh)
    ..setUint32(44, nonceLow);
  return packet;
}

/// 응답을 해석합니다. 믿을 수 없는 응답이면 null.
SntpSample? parseSntpResponse(
  Uint8List packet, {
  required int nonceHigh,
  required int nonceLow,
  required int sentUs,
  required int receivedUs,
}) {
  if (packet.length < 48) return null;
  final data = ByteData.sublistView(packet);
  final leap = packet[0] >> 6;
  final mode = packet[0] & 7;
  final stratum = packet[1];
  if (mode != 4 || leap == 3 || stratum == 0 || stratum > 15) return null;
  if (data.getUint32(24) != nonceHigh || data.getUint32(28) != nonceLow) {
    return null;
  }

  final receivedAtServer = _ntpToEpochUs(data.getUint32(32), data.getUint32(36));
  final sentFromServer = _ntpToEpochUs(data.getUint32(40), data.getUint32(44));
  final serverTime = sentFromServer - receivedAtServer;
  if (serverTime < 0) return null;

  final delay = math.max(0, (receivedUs - sentUs) - serverTime);
  final offset =
      ((receivedAtServer - sentUs) + (sentFromServer - receivedUs)) ~/ 2;
  final rootDelay = data.getUint32(4) * 1000000 ~/ 65536;
  final rootDispersion = data.getUint32(8) * 1000000 ~/ 65536;
  return SntpSample(
    offsetUs: offset,
    delayUs: delay,
    errorUs: delay ~/ 2 + rootDelay ~/ 2 + rootDispersion + 200,
    stratum: stratum,
  );
}

/// NTP는 1900년을 기준으로 32비트 초를 쓰므로 2036년에 한 바퀴 돕니다.
/// 최상위 비트가 0이면 두 번째 바퀴로 해석합니다.
int _ntpToEpochUs(int seconds, int fraction) {
  const unixEpochInNtp = 2208988800;
  final era = seconds < 0x80000000 ? 0x100000000 : 0;
  final epochSeconds = seconds + era - unixEpochInNtp;
  // 2^32로 나누는 소수부를 웹(53비트 정수)에서도 안전하게 계산합니다.
  final micros = (fraction / 4294967296.0 * 1000000).round();
  return epochSeconds * 1000000 + micros;
}
