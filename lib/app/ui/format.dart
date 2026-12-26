import '../core/time/sync_types.dart';
import '../core/time/time_source.dart';
import '../core/timing/countdown_text.dart';
import '../core/timing/kst.dart';
import '../core/timing/opening.dart';
import '../data/ticket.dart';

/// `±4ms`, 1초가 넘으면 `±1.2초`.
String errorText(int us) {
  if (us >= 1000000) return '±${(us / 1e6).toStringAsFixed(1)}초';
  return '±${(us / 1000).ceil()}ms';
}

/// `12ms`, 1초가 넘으면 `1.2초`, 1분이 넘으면 `3분`.
String durationText(int us) {
  final abs = us.abs();
  if (abs >= 60000000) return spokenDuration(abs);
  if (abs >= 1000000) return '${(abs / 1e6).toStringAsFixed(1)}초';
  return '${(abs / 1000).round()}ms';
}

/// 부호를 붙인 밀리초. `+84ms`, `−12ms`.
String signedText(int us) {
  final ms = (us / 1000).round();
  if (ms == 0) return '0ms';
  return ms > 0 ? '+${durationText(us)}' : '−${durationText(us)}';
}

/// 티켓이 열리는 때. `오늘 오후 8시`, `매시 정각`.
String openingText(Opening opening, {required int nowUs}) => switch (opening) {
      final OnceOpening o =>
        '${friendlyDate(instantOf(o.atUs), now: instantOf(nowUs))} '
            '${spokenClock(instantOf(o.atUs))}',
      final RepeatOpening r => r.label,
    };

/// 시계의 상태를 한마디로. [brief]면 시계 칸처럼 무엇의 이야기인지 뻔한 자리에 맞게
/// 줄입니다.
String verdictText(SyncResult result, ClockBasis basis, {bool brief = false}) {
  if (basis == ClockBasis.server && result.serverClock != null) {
    return '서버로 고정';
  }
  if (basis == ClockBasis.standard && result.standard != null) {
    return '표준시로 고정';
  }
  final ahead = result.serverAheadUs ?? 0;
  return switch (result.verdict) {
    ClockVerdict.matched => '표준시와 일치',
    ClockVerdict.lagging || ClockVerdict.unstable => '표준시 기준',
    ClockVerdict.skewed =>
      '${brief ? '' : '서버가 '}${durationText(ahead)} '
          '${ahead > 0 ? '빨라요' : '느려요'}',
    ClockVerdict.unverified => '서버 시각 기준',
    ClockVerdict.standardOnly =>
      result.source is StandardSource ? '한국 표준시' : '표준시 기준',
    ClockVerdict.deviceOnly => '기기 시계',
  };
}

/// 다른 사람에게 보내는 글. 받은 사람이 앱에 그대로 붙여넣으면 티켓이 됩니다.
String shareText(Ticket ticket) {
  final opening = ticket.opening;
  final when = switch (opening) {
    final OnceOpening o => () {
        final t = instantOf(o.atUs).inKst;
        return '${t.year}년 ${t.month}월 ${t.day}일 '
            '${spokenClock(instantOf(o.atUs))}';
      }(),
    final RepeatOpening r => r.label,
  };
  return [
    ticket.displayTitle,
    '예매처: ${ticket.placeName}',
    '티켓 오픈: $when',
    if (ticket.link != null) '${ticket.link}',
  ].join('\n');
}
