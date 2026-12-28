import '../timing/kst.dart';

/// 글에 적힌 날짜 하나. [start]와 [end]는 줄에서의 자리입니다.
class WrittenDate {
  const WrittenDate(this.year, this.month, this.day, this.start, this.end,
      {this.guessed = false, this.weekdayOnly = false});

  final int year, month, day, start, end;

  /// 달이나 연도를 짐작으로 채웠는지.
  final bool guessed;

  /// `금요일`이라고만 적혀 있어서 가장 가까운 날로 본 것인지.
  final bool weekdayOnly;
}

/// 글에 적힌 시각 하나.
class WrittenTime {
  const WrittenTime(this.hour, this.minute, this.second, this.start, this.end,
      {this.guessed = false});

  final int hour, minute, second, start, end;

  /// 오전인지 오후인지 짐작했는지.
  final bool guessed;

  int get _ofDay => hour * 3600 + minute * 60 + second;
}

/// 한 줄에 적힌 일정 하나. 날짜만 적혀 있거나 시각만 적혀 있기도 합니다.
class Moment {
  Moment(this.date, this.time, this.start, this.end,
      {this.borrows = false, this.abroad = false})
      : stop = end;

  final WrittenDate? date;
  final WrittenTime? time;
  final int start, end;

  /// 앞의 일정이나 윗줄에 적힌 날짜를 함께 쓰는지.
  final bool borrows;

  /// `6AM EST`처럼 한국과 다른 곳의 시각인지.
  final bool abroad;

  /// 뒤에 `~ 11시 59분`이 이어지면 그것이 끝나는 자리.
  int stop;

  /// `~` 뒤에 적힌, 끝나는 때인지.
  bool closes = false;
}

/// 한 줄에서 살펴볼 날짜와 시각의 수.
const _most = 80;

// ── 날짜 ─────────────────────────────────────────────────────

/// `2027.1.8`, `'27/1/8`, `2027년 1월 8일`. 나누는 기호는 앞뒤가 같아야 하고, 시각의
/// 뒷부분을 연도로 읽지 않습니다. `20:00 / 1/8`은 2000년이 아닙니다.
final fullDate = RegExp(
    r"(?:(?<!\d)(20\d{2})|(?<![\d:./\-])'?(\d{2}))\s*"
    r'(?:년\s*(\d{1,2})\s*[월.]|([./\-])\s*(\d{1,2})\s*\4)\s*'
    r'(\d{1,2})(?:\s*일)?\.?(?!\d|:\d|시)');
final monthDay = RegExp(r'(?<![\d.])(\d{1,2})\s*월\s*(\d{1,2})'
    r'(?:\s*일|(?=\s*[(\[]\s*[월화수목금토일]\s*[)\]]))');

/// `1/8`, `1.8`, `1. 8.`. 뒤에 숫자가 또 이어지면 날짜가 아니지만, 그것이 시각이면
/// 괜찮습니다.
final _shortDate = RegExp(r'(?<![\d.:/])(\d{1,2})(?:/|\s*\.\s*)(\d{1,2})'
    r'(?![\d:]|\s*[./]\s*\d(?!\d?\s*[:시]))\.?');

/// `January 8, 2027`. 이름 속의 `Junior 8`은 6월이 아닙니다.
final _englishDate = RegExp(
    r'(?<![A-Za-z])(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
    r'aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?\s*'
    r'(\d{1,2})(?:st|nd|rd|th)?(?![\d:])(?:\s*,?\s*(20\d{2})(?!\d))?',
    caseSensitive: false);
const _englishMonths = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

/// `8일(금)`, `21일 오후 5시`, `~ 7(목)`. 달은 앞에 적힌 날짜를 따릅니다.
final _dayOnly = RegExp(r'(?<![\d./:]|[Dd]-)(\d{1,2})'
    r'(?:\s*일(?=\s*(?:[(\[]\s*)?[월화수목금토일](?:요일|\s*[)\]])|'
    r'\s*(?:\([^()\d]{0,12}\)|[)\]])?\s*'
    r'(?:오전|오후|낮|밤|저녁|아침|새벽|정오|자정|[AaPp]\.?[Mm]|\d{1,2}\s*[:시]))|'
    r'(?=\s*[(\[]\s*[월화수목금토일]\s*[)\]]))');

final _weekdayTail = RegExp(
    r'\s*(?:[(\[]\s*(?:([월화수목금토일])(?:요일)?|(mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?)'
    r'(?=[\s,)\]/])\s*[)\]]?|([월화수목금토일])요일|'
    r'(mon|tue|wed|thu|fri|sat|sun)(?:day|sday|nesday|rsday|urday)?\.?(?![a-z]))',
    caseSensitive: false);
const _english = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

final _relativeDay = RegExp(r'(?<![가-힣])(오늘|내일|모레|글피)');
final _relativeWeek = RegExp(
    r'(이번|다다음|다음|차|(?<![가-힣])금)\s*주(?!\s*말)[^\d/|,·;]{0,14}?'
    r'(?<![가-힣])([월화수목금토일])(?:요일|(?![가-힣]))');
final _relativeMonth = RegExp(
    r'(이번\s*달|(?<![가-힣])이\s*달|다음\s*달|내\s*달|오는)\s*(\d{1,2})\s*일');
final _weekdayWord = RegExp(r'(?<![가-힣]|[~\-]\s?)([월화수목금토일])요일');
final _everyWeek = RegExp(r'매\s*주');

/// 지난 지 이만큼이 안 된 날짜는 내년이 아니라 올해에 지난 것입니다.
const _justPast = 45;

/// [line]에 적힌 날짜들. [above]는 바로 윗줄에, [last]는 그보다 앞의 어딘가에 마지막으로
/// 적힌 날짜입니다.
List<WrittenDate> findDates(String line, DateTime now,
    {WrittenDate? above, WrittenDate? last}) {
  final local = now.inKst;
  final today = DateTime.utc(local.year, local.month, local.day);
  final found = <WrittenDate>[];
  bool taken(Match m) =>
      found.length >= _most ||
      found.any((d) => m.start < d.end && m.end > d.start);

  void add(Match m, int? year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31 || taken(m)) return;
    final (stop, weekday) = _weekdayAt(line, m.end);
    final (y, doubt) = year == null
        ? _yearOf(month, day, weekday, today)
        : (
            year,
            weekday != null &&
                DateTime.utc(year, month, day).weekday != weekday
          );
    if (DateTime.utc(y, month, day).month != month) return;
    found.add(WrittenDate(y, month, day, m.start, stop, guessed: doubt));
  }

  for (final m in fullDate.allMatches(line)) {
    final short = m.group(2);
    final year = short == null ? int.parse(m.group(1)!) : 2000 + int.parse(short);
    if (short != null && (year < today.year - 1 || year > today.year + 3)) {
      continue;
    }
    add(m, year, int.parse(m.group(3) ?? m.group(5)!), int.parse(m.group(6)!));
  }
  for (final m in monthDay.allMatches(line)) {
    add(m, null, int.parse(m.group(1)!), int.parse(m.group(2)!));
  }
  for (final m in _shortDate.allMatches(line)) {
    add(m, null, int.parse(m.group(1)!), int.parse(m.group(2)!));
  }
  for (final m in _englishDate.allMatches(line)) {
    final month = m.group(1)!.substring(0, 3).toLowerCase();
    final year = m.group(3);
    add(m, year == null ? null : int.parse(year),
        _englishMonths.indexOf(month) + 1, int.parse(m.group(2)!));
  }
  for (final m in _relativeMonth.allMatches(line)) {
    final day = int.parse(m.group(2)!);
    final ahead = switch (m.group(1)![0]) {
      '이' => 0,
      '오' => day < today.day ? 1 : 0,
      _ => 1,
    };
    final month = DateTime.utc(today.year, today.month + ahead);
    add(m, month.year, month.month, day);
  }

  void put(DateTime day, int start, int end,
          {bool guessed = false, bool weekdayOnly = false}) =>
      found.add(WrittenDate(day.year, day.month, day.day, start, end,
          guessed: guessed, weekdayOnly: weekdayOnly));

  for (final m in _relativeDay.allMatches(line)) {
    if (taken(m)) continue;
    final days = const {'오늘': 0, '내일': 1, '모레': 2, '글피': 3}[m.group(1)]!;
    put(today.add(Duration(days: days)), m.start, m.end);
  }
  for (final m in _relativeWeek.allMatches(line)) {
    if (taken(m)) continue;
    final target = weekdayNames.indexOf(m.group(2)!) + 1;
    final weeks = switch (m.group(1)) {
      '다다음' => 2,
      '다음' || '차' => 1,
      _ => 0,
    };
    put(today.add(Duration(days: target - today.weekday + weeks * 7)), m.start,
        m.end);
  }
  for (final m in _dayOnly.allMatches(line)) {
    if (taken(m)) continue;
    var before = last;
    for (final d in found) {
      if (d.end <= m.start &&
          (identical(before, last) || d.start > before!.start)) {
        before = d;
      }
    }
    final (stop, weekday) = _weekdayAt(line, m.end);
    final day = int.parse(m.group(1)!);
    if (_followingDay(day, weekday, before, today) case (final at, final doubt)?) {
      put(at, m.start, stop, guessed: doubt);
    }
  }
  if (found.isEmpty && !_everyWeek.hasMatch(line)) {
    // 요일만 적은 메시지. 윗줄에 날짜가 있으면 거기서부터 셉니다.
    final words = _weekdayWord.allMatches(line).take(2).toList();
    if (words.length == 1) {
      final m = words.single;
      final from = above == null
          ? today
          : DateTime.utc(above.year, above.month, above.day);
      final target = weekdayNames.indexOf(m.group(1)!) + 1;
      put(from.add(Duration(days: (target - from.weekday) % 7)), m.start,
          m.end,
          guessed: above == null, weekdayOnly: above == null);
    }
  }
  return found..sort((a, b) => a.start.compareTo(b.start));
}

/// [at]에 이어 적힌 요일과 그것이 끝나는 자리.
(int, int?) _weekdayAt(String line, int at) {
  final m = _weekdayTail.matchAsPrefix(line, at);
  if (m == null) return (at, null);
  final korean = m.group(1) ?? m.group(3);
  return (
    m.end,
    1 +
        (korean != null
            ? weekdayNames.indexOf(korean)
            : _english.indexOf((m.group(2) ?? m.group(4)!).toLowerCase())),
  );
}

/// 연도 없이 적힌 날이 어느 해인지와, 적힌 요일이 그 해와 맞지 않는지.
///
/// 공지에 적힌 날은 대개 앞으로 올 날이지만, 며칠 전에 지난 선예매일 수도 있습니다.
(int, bool) _yearOf(int month, int day, int? weekday, DateTime today) {
  int ahead(int year) =>
      DateTime.utc(year, month, day).difference(today).inDays;
  bool fits(int year) =>
      weekday == null || DateTime.utc(year, month, day).weekday == weekday;
  var year = today.year;
  if (ahead(year) < -_justPast) {
    year++;
  } else if (ahead(year) > 365 - _justPast) {
    year--;
  }
  if (fits(year)) return (year, false);
  final days = ahead(year);
  if (days < 0 && fits(year + 1)) return (year + 1, false);
  if (days > 200 && fits(year - 1)) return (year - 1, false);
  return (year, true);
}

/// 달 없이 적힌 [day]일. 앞에 적힌 날짜 [before]에 이어지고, 요일이 맞지 않으면
/// 오늘부터 다시 찾아봅니다. 뒤의 값은 짐작이 섞였는지입니다.
(DateTime, bool)? _followingDay(
    int day, int? weekday, WrittenDate? before, DateTime today) {
  DateTime? first;
  for (final (from, months) in [
    if (before != null)
      (DateTime.utc(before.year, before.month, before.day), 2),
    (today, 3),
  ]) {
    for (var i = 0; i < months; i++) {
      final at = DateTime.utc(from.year, from.month + i, day);
      if (at.day != day || at.isBefore(from)) continue;
      if (weekday == null || at.weekday == weekday) {
        return (at, weekday == null && before == null);
      }
      first ??= at;
    }
  }
  return first == null ? null : (first, true);
}

// ── 시각 ─────────────────────────────────────────────────────

const _half =
    r'(오전|오후|낮|밤|저녁|아침|새벽|(?<![A-Za-z])[AaPp]\.?[Mm]\.?)';
final _colonTime = RegExp('(?:$_half\\s*)?(?<![\\d+])(\\d{1,2})\\s*:\\s*'
    '(\\d{2})(?!\\d)(?::(\\d{2})(?!\\d))?'
    '(?:\\s*([AaPp]\\.?[Mm]\\.?)(?![A-Za-z]))?');

/// `8시 10분 전부터`의 10분과 `8시 반드시`의 반은 시각이 아닙니다.
final _hourTime = RegExp('(?:$_half\\s*)?(?<![\\d+])(\\d{1,2})\\s*시(?!간|즌|리즈)'
    '(?:\\s*(\\d{1,2})\\s*분(?!\\s*(?:전|이내|동안|간|뒤|후))|'
    '\\s*(반)(?=부터|에|까지|쯤|정도|오픈|시작|[^가-힣]|\$))?'
    '(?:\\s*(\\d{1,2})\\s*초)?');
final _meridiemTime = RegExp(
    r'(?<![\d.:])(\d{1,2})\s*([AaPp]\.?[Mm]\.?)(?![A-Za-z])|'
    r'(?<![A-Za-z])([AaPp]\.?[Mm]\.?)\s*(\d{1,2})(?![\d:시])');

/// `8일 자정`은 8일이 시작하는 때로도, 끝나는 때로도 씁니다.
final _namedTime = RegExp(r'정오|자정');
final _explained = RegExp(r'\s*\(\s*(정오|자정)\s*\)');
final _openParen = RegExp(r'^\s*\(\s*$');

List<WrittenTime> findTimes(String line) {
  final found = <WrittenTime>[];

  void add(Match m, String? half, int hour, int minute, int second,
      {required bool written24, bool vague = false}) {
    if (hour > 24 || minute > 59 || second > 59) return;
    if (found.length >= _most ||
        found.any((t) => m.start < t.end && m.end > t.start)) {
      return;
    }
    var h = hour;
    var guessed = vague;
    switch (half?.replaceAll('.', '').toLowerCase()) {
      case '오후' || '저녁' || 'pm':
        if (h < 12) h += 12;
      case '낮':
        if (h < 6) h += 12;
      case '밤':
        if (h == 12) {
          h = 24;
        } else if (h >= 6 && h < 12) {
          h += 12;
        }
      case '오전' || '아침' || '새벽' || 'am':
        if (h == 12) h = 0;
      default:
        // 오전·오후가 없을 때: 24시간 표기가 아니면 흔한 오픈 시각으로 짐작합니다.
        if (!written24 && h >= 1 && h <= 8) {
          h += 12;
          guessed = true;
        } else if (!written24 && h >= 9 && h <= 11) {
          guessed = true;
        }
    }
    // `24시(자정)`은 같은 때를 두 번 적은 것입니다.
    final end = _explained.matchAsPrefix(line, m.end)?.end ?? m.end;
    found.add(WrittenTime(h, minute, second, m.start, end, guessed: guessed));
  }

  int number(String? digits) => digits == null ? 0 : int.parse(digits);
  for (final m in _colonTime.allMatches(line)) {
    final hour = m.group(2)!;
    add(m, m.group(1) ?? m.group(5), number(hour), number(m.group(3)),
        number(m.group(4)),
        written24: hour.length == 2);
  }
  for (final m in _hourTime.allMatches(line)) {
    final hour = m.group(2)!;
    add(m, m.group(1), number(hour),
        m.group(4) != null ? 30 : number(m.group(3)), number(m.group(5)),
        written24: hour.startsWith('0') || number(hour) > 12);
  }
  for (final m in _meridiemTime.allMatches(line)) {
    add(m, m.group(2) ?? m.group(3), number(m.group(1) ?? m.group(4)), 0, 0,
        written24: false);
  }
  for (final m in _namedTime.allMatches(line)) {
    // `자정(00:00)`은 숫자를 믿습니다.
    if (found.any((t) =>
        t.start >= m.end &&
        _openParen.hasMatch(line.substring(m.end, t.start)))) {
      continue;
    }
    final midnight = m.group(0) == '자정';
    add(m, null, midnight ? 24 : 12, 0, 0, written24: true, vague: midnight);
  }
  return found..sort((a, b) => a.start.compareTo(b.start));
}

// ── 시간대 ───────────────────────────────────────────────────

const _near = '한국|일본|서울|도쿄';
const _far = '현지|미국|동부|서부|뉴욕|LA|영국|런던|유럽|프랑스|파리|독일|중국|대만|홍콩|태국|방콕|'
    '싱가포르|베트남|인도네시아|말레이시아|필리핀|호주|브라질|멕시코';

/// 어느 곳의 시각인지 알려 주는 말. 첫 묶음이 있으면 한국과 시차가 없는 곳입니다.
final zoneWords = RegExp('(?<![A-Za-z])(?:'
    '([KkJj][Ss][Tt]|(?:UTC|GMT)\\s*\\+\\s*0?9(?::?00)?(?!\\d)|'
    '(?:$_near)\\s*(?:표준시|시[간각])|\\(\\s*(?:$_near)\\s*\\))|'
    '[ECMP][SD]?T|GMT|UTC|BST|CES?T|SGT|HKT|AE[SD]T|ICT|PHT|WIB|TWT|'
    '(?:$_far)\\s*(?:표준시|시[간각])|\\(\\s*(?:$_far)\\s*\\)'
    ')(?![A-Za-z])');
final _opening = RegExp(r'^[\s(\[]*$');
final _closing = RegExp(r'^[\s)\]:]*$');

/// [times] 가운데 외국의 시각들.
///
/// `20:00 KST`처럼 뒤에 적기도 하고 `현지시간 1월 8일 06:00`처럼 앞에 적기도 합니다.
Set<WrittenTime> _timesAbroad(
    String line, List<WrittenDate> dates, List<WrittenTime> times) {
  final zones = zoneWords.allMatches(line).take(_most).toList();
  if (zones.isEmpty || times.isEmpty) return const {};
  final leads = zones.first.start < times.first.start;
  final abroad = <WrittenTime>{}, home = <WrittenTime>{};
  for (final zone in zones) {
    WrittenTime? before, after;
    for (final t in times) {
      if (t.end <= zone.start) before = t;
      if (t.start >= zone.end) {
        after = t;
        break;
      }
    }
    final head = line.substring(before?.end ?? 0, zone.start);
    if (!_opening.hasMatch(head)) before = null;
    var tail = line.substring(zone.end, after?.start ?? line.length);
    for (final d in dates) {
      if (d.start < zone.end || after == null || d.end > after.start) continue;
      tail = line.substring(zone.end, d.start) +
          line.substring(d.end, after.start);
      break;
    }
    if (!_closing.hasMatch(tail)) after = null;
    // `20:00 (EST 06:00)`의 EST는 괄호 안에 함께 있는 시각의 것입니다.
    final inside = head.contains(RegExp(r'[(\[]')) &&
        !tail.contains(RegExp(r'[)\]]'));
    final whose =
        inside || leads ? after ?? before : before ?? after;
    if (whose != null) (zone.group(1) == null ? abroad : home).add(whose);
  }
  return abroad.difference(home);
}

// ── 일정 ─────────────────────────────────────────────────────

/// 앞에 적힌 때부터 이어진다는 말. 줄표는 일정과 일정 사이에 홀로 있을 때만입니다.
final _until = RegExp(r'[~∼〜]\s*(?:익일|당일|다음\s*날|같은\s*날)?\s*$');
final _through =
    RegExp(r'^\s*(?:부터|[\-–—])\s*(?:익일|당일|다음\s*날|같은\s*날)?\s*$');

/// 날짜와 시각이 나란히 붙어 있는지.
final _beside = RegExp(r'^[\s,()\[\]]*$');

/// 날짜와 시각을 짝지어 일정으로 묶습니다. [above]는 바로 윗줄의 날짜입니다.
List<Moment> findMoments(
    String line, List<WrittenDate> dates, List<WrittenTime> written,
    {WrittenDate? above}) {
  // 붙여 쓴 글에서는 날짜의 끝과 시각의 처음이 겹쳐 읽히기도 합니다.
  final times = [
    for (final t in written)
      if (!dates.any((d) => t.start < d.end && t.end > d.start)) t,
  ];
  if (times.isEmpty) return const [];
  final abroad = _timesAbroad(line, dates, times);
  bool beside(int from, int to) =>
      from <= to && _beside.hasMatch(line.substring(from, to));
  var ahead = 0, behind = 0;
  for (final d in dates) {
    if (times.any((t) => beside(t.end, d.start))) ahead++;
    if (times.any((t) => beside(d.end, t.start))) behind++;
  }
  var moments = ahead > behind
      ? _timeFirst(dates, times, abroad)
      : _dateFirst(dates, times, abroad, above);
  if (dates.isNotEmpty &&
      moments.every((m) => m.date == null || m.time == null)) {
    moments = _timeFirst(dates, times, abroad);
  }

  // `오후 8시 ~ 11시 59분`은 한 일정입니다.
  final result = <Moment>[];
  for (final m in moments) {
    final before = result.lastOrNull;
    final gap = line.substring(before?.stop ?? 0, m.start);
    if (_until.hasMatch(gap) || before != null && _through.hasMatch(gap)) {
      if (before?.time != null) {
        before!.stop = m.end;
        continue;
      }
      m.closes = true;
    }
    result.add(m);
  }
  return result;
}

/// `1월 8일 오후 8시`. 시각은 앞에 적힌 날짜와 짝이고, `1월 8일 오후 2시 선예매, 오후
/// 8시 일반예매`처럼 날짜 하나를 나눠 쓰기도 합니다.
List<Moment> _dateFirst(List<WrittenDate> dates, List<WrittenTime> times,
    Set<WrittenTime> abroad, WrittenDate? above) {
  final result = <Moment>[];
  // 날짜와 시각이 하나씩뿐이면 사이에 긴 이름이 끼어 있어도 짝입니다.
  final reach = dates.length == 1 && times.length == 1 ? 60 : 24;
  WrittenDate? open;
  void leave() {
    if (open case final date?) {
      result.add(Moment(date, null, date.start, date.end));
    }
    open = null;
  }

  var next = 0;
  for (final time in times) {
    for (; next < dates.length && dates[next].start < time.start; next++) {
      leave();
      open = dates[next];
    }
    if (open case final date? when time.start - date.end < reach) {
      open = null;
      result.add(Moment(date, time, date.start, time.end,
          abroad: abroad.contains(time)));
      continue;
    }
    leave();
    final before = result.lastOrNull;
    final shares = before != null &&
        before.time != null &&
        time.start - before.end < 40;
    result.add(Moment(
        shares
            ? before.date
            : dates.isEmpty
                ? above
                : null,
        shares ? _after(before.time!, time) : time,
        time.start,
        time.end,
        borrows: true,
        abroad: abroad.contains(time)));
  }
  leave();
  for (; next < dates.length; next++) {
    result.add(
        Moment(dates[next], null, dates[next].start, dates[next].end));
  }
  return result;
}

/// `오후 8시 선예매, 9시 일반예매`의 9시는 오후입니다.
WrittenTime _after(WrittenTime before, WrittenTime time) =>
    time.guessed && time.hour < 12 && time._ofDay < before._ofDay
        ? WrittenTime(time.hour + 12, time.minute, time.second, time.start,
            time.end, guessed: true)
        : time;

/// `8PM 1월 8일`처럼 시각을 먼저 적은 줄.
List<Moment> _timeFirst(List<WrittenDate> dates, List<WrittenTime> times,
    Set<WrittenTime> abroad) {
  final result = <Moment>[];
  var from = 0;
  for (final date in dates) {
    final near = times
        .where((t) => t.start >= from && t.end <= date.start)
        .where((t) => date.start - t.end < 24)
        .toList();
    final time =
        near.where((t) => !abroad.contains(t)).lastOrNull ?? near.lastOrNull;
    result.add(Moment(date, time, time?.start ?? date.start, date.end,
        abroad: abroad.contains(time)));
    from = date.end;
  }
  return result;
}
