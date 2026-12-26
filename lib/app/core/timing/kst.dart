/// 한국 표준시(UTC+9) 달력.
///
/// 예매 시각은 언제나 한국 시간으로 발표됩니다. 해외에 있거나 기기 시간대가 달라도
/// 같은 순간을 가리키도록, 기기의 시간대를 거치지 않고 직접 계산합니다. 한국은
/// 서머타임이 없어 고정된 9시간으로 충분합니다.
const kstOffset = Duration(hours: 9);

/// 한국 달력의 날짜와 시각이 가리키는 순간.
DateTime kst(
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
  int second = 0,
]) =>
    DateTime.utc(year, month, day, hour, minute, second).subtract(kstOffset);

/// epoch 마이크로초를 순간으로.
DateTime instantOf(int epochUs) =>
    DateTime.fromMicrosecondsSinceEpoch(epochUs, isUtc: true);

extension KstView on DateTime {
  /// 한국 달력으로 읽은 연·월·일·시·분·초. 화면에 적을 때만 씁니다.
  DateTime get inKst => toUtc().add(kstOffset);

  int get epochUs => microsecondsSinceEpoch;
}

const weekdayNames = ['월', '화', '수', '목', '금', '토', '일'];

String two(int v) => v.toString().padLeft(2, '0');

/// `20:00` 또는 초가 있으면 `20:00:30`.
String clockLabel(DateTime instant) {
  final t = instant.inKst;
  final base = '${two(t.hour)}:${two(t.minute)}';
  return t.second == 0 ? base : '$base:${two(t.second)}';
}

/// 사람이 말하듯 적은 시각. `오후 8시`, `오전 10시 30분`.
String spokenClock(DateTime instant) {
  final t = instant.inKst;
  final noon = t.hour == 12;
  final half = t.hour < 12 ? '오전' : '오후';
  final hour = noon ? 12 : (t.hour % 12 == 0 ? 12 : t.hour % 12);
  final minute = t.minute == 0 ? '' : ' ${t.minute}분';
  final second = t.second == 0 ? '' : ' ${t.second}초';
  return '$half $hour시$minute$second';
}

/// `1월 8일 (금)`. 올해가 아니면 연도를 붙입니다.
String dateLabel(DateTime instant, {required DateTime now}) {
  final t = instant.inKst;
  final base = '${t.month}월 ${t.day}일 (${weekdayNames[t.weekday - 1]})';
  return t.year == now.inKst.year ? base : '${t.year}년 $base';
}

/// 두 순간 사이의 달력 날짜 차이. 오늘이면 0, 내일이면 1.
int daysBetween(DateTime from, DateTime to) {
  final a = from.inKst;
  final b = to.inKst;
  return DateTime.utc(b.year, b.month, b.day)
      .difference(DateTime.utc(a.year, a.month, a.day))
      .inDays;
}

/// `오늘`, `내일`, `모레` 또는 `1월 8일 (금)`.
String friendlyDate(DateTime instant, {required DateTime now}) =>
    switch (daysBetween(now, instant)) {
      0 => '오늘',
      1 => '내일',
      2 => '모레',
      _ => dateLabel(instant, now: now),
    };
