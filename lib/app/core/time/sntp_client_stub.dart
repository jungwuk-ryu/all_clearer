import 'monotonic_clock.dart';
import 'sntp_packet.dart';

/// 웹에서는 UDP를 쓸 수 없습니다.
Future<SntpSample?> querySntp(
  String host, {
  required MonotonicClock clock,
  int samples = 3,
  Duration timeout = const Duration(milliseconds: 1500),
}) async =>
    null;
