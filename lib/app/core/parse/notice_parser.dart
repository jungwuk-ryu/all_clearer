import '../../data/sites.dart';
import '../time/time_source.dart';
import '../timing/kst.dart';

/// 공지에서 찾아낸 오픈 시각 하나.
class NoticeOpening {
  const NoticeOpening({
    required this.at,
    required this.score,
    this.label,
    this.guessed = false,
  });

  final DateTime at;

  /// `팬클럽 선예매`, `일반예매` 같은 구분.
  final String? label;

  /// 오전·오후나 연도를 짐작으로 채웠는지. 화면에서 한 번 더 확인을 부탁합니다.
  final bool guessed;
  final int score;
}

/// 공지 한 편을 해석한 결과.
class Notice {
  const Notice({
    required this.openings,
    this.title,
    this.site,
    this.source,
    this.url,
    this.category,
    this.captcha = false,
  });

  final String? title;
  final Site? site;

  /// 목록에 없는 곳이라도 주소가 있으면 채워집니다.
  final SiteSource? source;
  final Uri? url;
  final TicketCategory? category;

  /// 보안문자가 나온다고 적혀 있는지. 예매처마다 "안심예매", "자동예매방지(CAPTCHA)"
  /// 같은 말로 공연 페이지에 적어 둡니다.
  final bool captcha;

  /// 오픈으로 보이는 시각들. 앞에 있을수록 확실합니다.
  final List<NoticeOpening> openings;

  bool get isEmpty => openings.isEmpty && title == null && source == null;
}

/// 예매 공지를 통째로 붙여넣으면 제목·예매처·오픈 시각을 찾아냅니다.
///
/// 공지에는 오픈 시각 말고도 공연 날짜, 예매 마감, 취소 기한 같은 날짜가 잔뜩 섞여
/// 있습니다. 날짜를 모두 뽑은 뒤 주변에 적힌 말을 보고 점수를 매겨 고릅니다.
Notice parseNotice(String raw, {required DateTime now}) {
  final text = _normalize(raw);
  final lines = text.split('\n').map((l) => l.trim()).toList();

  final url = _findUrl(text);
  final site = (url == null ? null : siteForHost(url.host)) ?? _findSite(text);
  final source =
      site?.source ?? (url == null ? null : SiteSource.tryParse('$url'));

  final found = <NoticeOpening>[];
  _Date? carried;
  var carriedFrom = -9;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.isEmpty) continue;
    final dates = _findDates(line, now);
    final times = _findTimes(line);
    for (final time in times) {
      // 시각 바로 앞에 적힌 날짜가 짝입니다. 없으면 바로 윗줄의 날짜를 씁니다.
      _Date? date;
      for (final d in dates) {
        if (d.end <= time.start && time.start - d.end < 24) date = d;
      }
      date ??= dates.isEmpty && i - carriedFrom <= 1 ? carried : null;
      if (date == null && dates.isNotEmpty && dates.first.start > time.end) {
        if (dates.first.start - time.end < 12) date = dates.first;
      }
      if (date == null) continue;
      final context = _Context(lines, i, date, time);
      final at = kst(date.year, date.month, date.day, time.hour, time.minute,
          time.second);
      found.add(NoticeOpening(
        at: at,
        score: context.score(at, now),
        label: context.label,
        guessed: date.guessed || time.guessed,
      ));
    }
    if (dates.isNotEmpty) {
      carried = dates.last;
      carriedFrom = i;
    }
  }

  final byTime = <int, NoticeOpening>{};
  for (final o in found) {
    final key = o.at.microsecondsSinceEpoch;
    final existing = byTime[key];
    if (existing == null || o.score > existing.score) {
      byTime[key] = NoticeOpening(
        at: o.at,
        score: o.score,
        label: o.label ?? existing?.label,
        guessed: o.guessed,
      );
    }
  }
  final openings = byTime.values.toList()
    ..sort((a, b) =>
        a.score != b.score ? b.score.compareTo(a.score) : a.at.compareTo(b.at));
  // 확실한 후보가 있으면 공연 날짜처럼 보이는 것은 버립니다.
  if (openings.isNotEmpty && openings.first.score > 0) {
    openings.removeWhere((o) => o.score <= 0);
  }

  return Notice(
    title: _findTitle(lines, site),
    site: site,
    source: source,
    url: url,
    category: _findCategory(text) ?? site?.category,
    captcha: _captcha.hasMatch(text),
    openings: openings.take(6).toList(),
  );
}

final _captcha = RegExp(
    r'(보안\s*문자|안심\s*예매|자동\s*예매\s*방지|captcha|캡[차챠])'
    r'(?![^\n.]{0,20}(미적용|않|없|제외))',
    caseSensitive: false);

String _normalize(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      buffer.writeCharCode(rune - 0xFEE0);
    } else if (rune == 0x3000 || rune == 0xA0 || rune == 0x200B) {
      buffer.write(' ');
    } else if (rune == 0x0D) {
      continue;
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().replaceAll(RegExp(r'[ \t]+'), ' ');
}

// ── 주소와 예매처 ─────────────────────────────────────────────

final _urlPattern = RegExp(
    r'''(https?://[^\s<>"'）)\]]+)|((?:[a-z0-9-]+\.)+(?:com|co\.kr|kr|net|io|jp|org)(?:/[^\s<>"'）)\]]*)?)''',
    caseSensitive: false);

Uri? _findUrl(String text) {
  Uri? first;
  for (final m in _urlPattern.allMatches(text)) {
    var found = m.group(0)!;
    // 이메일 주소의 뒷부분은 사이트가 아닙니다.
    if (m.start > 0 && text[m.start - 1] == '@') continue;
    if (!found.startsWith('http')) found = 'https://$found';
    final uri = Uri.tryParse(found);
    if (uri == null || !uri.host.contains('.')) continue;
    if (siteForHost(uri.host) != null) return uri;
    first ??= uri;
  }
  return first;
}

Site? _findSite(String text) {
  final flat = text.replaceAll(' ', '').toLowerCase();
  Site? best;
  var bestAt = 1 << 30;
  for (final site in sites) {
    for (final name in [site.name, ...site.aliases]) {
      final key = name.replaceAll(' ', '').toLowerCase();
      if (key.length < 3 && !RegExp(r'[가-힣]{2}').hasMatch(key)) continue;
      final at = flat.indexOf(key);
      if (at >= 0 && at < bestAt) {
        best = site;
        bestAt = at;
      }
    }
  }
  return best;
}

TicketCategory? _findCategory(String text) {
  if (RegExp(r'수강\s*신청|수강정정|장바구니\s*신청').hasMatch(text)) {
    return TicketCategory.school;
  }
  if (RegExp(r'KBO|K\s?리그|프로야구|야구|축구|농구|배구|홈\s?경기|경기\s?예매', caseSensitive: false)
      .hasMatch(text)) {
    return TicketCategory.sports;
  }
  if (RegExp(r'콘서트|뮤지컬|연극|팬\s?미팅|공연|페스티벌|리사이틀|concert|tour|전시',
          caseSensitive: false)
      .hasMatch(text)) {
    return TicketCategory.show;
  }
  if (RegExp(r'승차권|캠핑|야영장|휴양림|예약\s?오픈').hasMatch(text)) {
    return TicketCategory.booking;
  }
  return null;
}

// ── 날짜 ─────────────────────────────────────────────────────

class _Date {
  const _Date(this.year, this.month, this.day, this.start, this.end,
      {this.guessed = false});

  final int year, month, day, start, end;
  final bool guessed;
}

final _fullDate =
    RegExp(r"(20\d{2}|'?\d{2})\s*[년.\-/]\s*(\d{1,2})\s*[월.\-/]\s*(\d{1,2})(?:\s*일)?\.?");
final _monthDay = RegExp(r'(?<![\d.])(\d{1,2})\s*월\s*(\d{1,2})\s*일');
final _shortDate =
    RegExp(r'(?<![\d.:/\-])(\d{1,2})\s*[./]\s*(\d{1,2})(?![\d:]|\s*[./]\s*\d)');
final _weekdayTail = RegExp(r'^\s*[(\[]?\s*([월화수목금토일])(?:요일)?\s*[)\]]?');
final _relative = RegExp(r'오늘|내일|모레|글피');
final _relativeWeek =
    RegExp(r'(이번|금|다음|차)\s*주\s*([월화수목금토일])(?:요일)?');

List<_Date> _findDates(String line, DateTime now) {
  final result = <_Date>[];
  bool overlaps(int start, int end) =>
      result.any((d) => start < d.end && end > d.start);
  bool valid(int m, int d) => m >= 1 && m <= 12 && d >= 1 && d <= 31;

  void add(int? year, int month, int day, int start, int end) {
    if (!valid(month, day) || overlaps(start, end)) return;
    var guessed = false;
    var y = year;
    if (y == null) {
      // 연도가 없으면 가장 가까운 미래로 봅니다.
      y = now.inKst.year;
      final today = kst(now.inKst.year, now.inKst.month, now.inKst.day);
      if (kst(y, month, day).isBefore(today)) y++;
    }
    final tail = _weekdayTail.firstMatch(line.substring(end));
    var stop = end;
    if (tail != null && tail.group(0)!.trim().isNotEmpty) {
      final says = weekdayNames.indexOf(tail.group(1)!) + 1;
      final bracketed = RegExp(r'[(\[]').hasMatch(tail.group(0)!) ||
          tail.group(0)!.contains('요일');
      if (bracketed) {
        stop = end + tail.end;
        // 적힌 요일과 다르면 연도나 날짜가 잘못되었을 수 있습니다.
        if (DateTime.utc(y, month, day).weekday != says) guessed = true;
      }
    }
    result.add(_Date(y, month, day, start, stop, guessed: guessed));
  }

  for (final m in _fullDate.allMatches(line)) {
    final raw = m.group(1)!.replaceAll("'", '');
    final year = int.parse(raw);
    add(raw.length == 2 ? 2000 + year : year, int.parse(m.group(2)!),
        int.parse(m.group(3)!), m.start, m.end);
  }
  for (final m in _monthDay.allMatches(line)) {
    add(null, int.parse(m.group(1)!), int.parse(m.group(2)!), m.start, m.end);
  }
  for (final m in _shortDate.allMatches(line)) {
    add(null, int.parse(m.group(1)!), int.parse(m.group(2)!), m.start, m.end);
  }
  void addInstant(DateTime day, int start, int end) {
    if (overlaps(start, end)) return;
    final t = day.inKst;
    result.add(_Date(t.year, t.month, t.day, start, end));
  }

  for (final m in _relative.allMatches(line)) {
    final days = const {'오늘': 0, '내일': 1, '모레': 2, '글피': 3}[m.group(0)]!;
    addInstant(now.add(Duration(days: days)), m.start, m.end);
  }
  for (final m in _relativeWeek.allMatches(line)) {
    final target = weekdayNames.indexOf(m.group(2)!) + 1;
    final next = m.group(1) == '다음' || m.group(1) == '차';
    final days = target - now.inKst.weekday + (next ? 7 : 0);
    addInstant(now.add(Duration(days: days)), m.start, m.end);
  }
  return result..sort((a, b) => a.start.compareTo(b.start));
}

// ── 시각 ─────────────────────────────────────────────────────

class _Time {
  const _Time(this.hour, this.minute, this.second, this.start, this.end,
      {this.guessed = false});

  final int hour, minute, second, start, end;
  final bool guessed;
}

const _half = r'(오전|오후|낮|밤|저녁|아침|새벽|[AaPp]\.?[Mm]\.?)';
final _colonTime = RegExp(
    '$_half?\\s*(?<!\\d)(\\d{1,2})\\s*:\\s*(\\d{2})(?::(\\d{2}))?\\s*([AaPp]\\.?[Mm]\\.?)?');
final _hourTime = RegExp(
    '$_half?\\s*(?<!\\d)(\\d{1,2})\\s*시(?!\\s*간)(?:\\s*(\\d{1,2})\\s*분|\\s*(반))?(?:\\s*(\\d{1,2})\\s*초)?');
final _meridiemTime = RegExp(
    r'(?<!\d)(\d{1,2})\s*([AaPp]\.?[Mm]\.?)(?![A-Za-z])|([AaPp]\.?[Mm]\.?)\s*(\d{1,2})(?![\d:시])');
final _namedTime = RegExp(r'정오|자정');

List<_Time> _findTimes(String line) {
  final result = <_Time>[];
  bool overlaps(int start, int end) =>
      result.any((t) => start < t.end && end > t.start);

  void add(String? half, int hour, int minute, int second, int start, int end,
      {required bool written24}) {
    if (hour > 24 || minute > 59 || second > 59 || overlaps(start, end)) return;
    var h = hour;
    var guessed = false;
    final mark = half?.replaceAll('.', '').toLowerCase();
    switch (mark) {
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
    final lead = line.substring(start, end).length -
        line.substring(start, end).trimLeft().length;
    result.add(_Time(h, minute, second, start + lead, end, guessed: guessed));
  }

  for (final m in _colonTime.allMatches(line)) {
    final hour = m.group(2)!;
    add(m.group(1) ?? m.group(5), int.parse(hour), int.parse(m.group(3)!),
        int.parse(m.group(4) ?? '0'), m.start, m.end,
        written24: hour.length == 2);
  }
  for (final m in _hourTime.allMatches(line)) {
    final hour = m.group(2)!;
    add(
        m.group(1),
        int.parse(hour),
        m.group(4) != null ? 30 : int.parse(m.group(3) ?? '0'),
        int.parse(m.group(5) ?? '0'),
        m.start,
        m.end,
        written24: hour.startsWith('0') || int.parse(hour) > 12);
  }
  for (final m in _meridiemTime.allMatches(line)) {
    add(m.group(2) ?? m.group(3), int.parse(m.group(1) ?? m.group(4)!), 0, 0,
        m.start, m.end,
        written24: false);
  }
  for (final m in _namedTime.allMatches(line)) {
    add('오전', m.group(0) == '정오' ? 0 : 24, 0, 0, m.start, m.end,
        written24: true);
    if (m.group(0) == '정오' && result.isNotEmpty) {
      result.last = _Time(12, 0, 0, m.start, m.end);
    }
  }
  return result..sort((a, b) => a.start.compareTo(b.start));
}

// ── 맥락 ─────────────────────────────────────────────────────

final _openWords = RegExp(
    r'티켓\s*오픈|예매\s*오픈|판매\s*오픈|오픈\s*일|선\s*예매|일반\s*예매|예매\s*일|예매\s*시작|판매\s*시작|판매\s*개시|신청\s*시작|예약\s*시작|수강\s*신청|응모\s*시작|발매|오픈|\bopen\b|on\s*sale|부터',
    caseSensitive: false);
final _strongOpenWords =
    RegExp(r'티켓\s*오픈|예매\s*오픈|선\s*예매|일반\s*예매|수강\s*신청|예매\s*시작|판매\s*시작|오픈\s*일');
final _otherWords = RegExp(
    r'공연\s*일시|공연\s*기간|공연\s*일(?!반)|일\s*시\s*:|관람|경기\s*(일|시간)|입장|개막|당첨|발표|취소|환불|배송|마감|종료|까지|수령|회원\s*인증|인증\s*기간|점검|문의|상담|운영\s*시간|교환|장소|티켓\s*배부');

final _labels = <(RegExp, String)>[
  (RegExp(r'(팬\s*클럽|팬클럽|멤버십|멤버쉽|membership)[^\n]{0,8}선\s*예매', caseSensitive: false), '팬클럽 선예매'),
  (RegExp(r'선\s*예매|pre-?sale', caseSensitive: false), '선예매'),
  (RegExp(r'일반\s*예매|일반\s*판매|general', caseSensitive: false), '일반예매'),
  (RegExp(r'추가\s*(오픈|예매|판매)|잔여석'), '추가 오픈'),
  (RegExp(r'([1-9])\s*차'), ''),
];

class _Context {
  _Context(List<String> lines, int index, this.date, this.time)
      : line = lines[index],
        previous = _previous(lines, index);

  final String line;
  final String previous;
  final _Date date;
  final _Time time;

  /// 바로 윗줄. 윗줄이 날짜뿐이라면 그 위의 소제목까지 봅니다.
  static String _previous(List<String> lines, int index) {
    final above = <String>[];
    for (var i = index - 1; i >= 0 && i >= index - 3; i--) {
      if (lines[i].isEmpty) continue;
      above.add(lines[i]);
      if (_openWords.hasMatch(lines[i]) || _otherWords.hasMatch(lines[i])) {
        break;
      }
    }
    return above.join(' ');
  }

  int get _from => date.start < line.length && date.end <= time.start
      ? date.start
      : time.start;

  int score(DateTime at, DateTime now) {
    var score = 0;
    final before = line.substring(0, _from.clamp(0, line.length));
    final after = line.substring(time.end.clamp(0, line.length));
    if (_openWords.hasMatch(line)) score += 4;
    if (_strongOpenWords.hasMatch(line)) score += 3;
    if (_strongOpenWords.hasMatch(previous)) score += 3;
    if (_otherWords.hasMatch(line)) score -= 6;
    if (_otherWords.hasMatch(previous) && !_openWords.hasMatch(line)) {
      score -= 4;
    }
    // "시작 ~ 끝" 가운데 끝에 적힌 시각은 오픈이 아닙니다.
    if (RegExp(r'[~∼〜–]\s*$').hasMatch(before.trimRight())) score -= 20;
    if (RegExp(r'^\s*(까지|마감|종료)').hasMatch(after)) score -= 8;
    if (at.isBefore(now)) score -= 5;
    return score;
  }

  String? get label {
    for (final scope in [line, previous]) {
      for (final (pattern, name) in _labels) {
        final m = pattern.firstMatch(scope);
        if (m == null) continue;
        return name.isEmpty ? '${m.group(1)}차' : name;
      }
    }
    return null;
  }
}

// ── 제목 ─────────────────────────────────────────────────────

final _quoted = RegExp(r'[〈《「『<≪]([^〉》」』>≫\n]{2,60})[〉》」』>≫]');
final _tag = RegExp(r'^\s*[\[【(]([^\]】)]*)[\]】)]\s*');
final _noise = RegExp(
    r'(티켓|예매|판매|선예매|일반예매)?\s*(오픈|예매)?\s*(일정)?\s*(안내|공지|알림|사전\s*안내)\s*(드립니다)?\.?\s*$');

/// 티켓에 적기 좋은 길이. 이보다 길면 〈〉로 묶인 이름만 씁니다.
const _shortTitle = 32;

String? _findTitle(List<String> lines, Site? site) {
  final head = lines.where((l) => l.isNotEmpty).take(8).toList();
  // 공연 이름은 대개 〈〉로 묶여 있습니다. 누구의 공연인지까지 적혀 있으면 함께 씁니다.
  for (final line in head) {
    final m = _quoted.firstMatch(line);
    if (m == null || _isHeading(m.group(1)!)) continue;
    final whole = _cleanTitle(line);
    if (whole.contains(m.group(0)!) && whole.length <= _shortTitle) {
      return whole;
    }
    return m.group(1)!.trim();
  }
  for (final line in head) {
    if (_urlPattern.hasMatch(line) && line.length < 80) continue;
    final title = _cleanTitle(line);
    if (title.length < 2 || title.length > 70) continue;
    if (_findTimes(title).isNotEmpty) continue;
    if (_monthDay.hasMatch(title) || _fullDate.hasMatch(title)) continue;
    if (_isHeading(title)) continue;
    if (site != null && [site.name, ...site.aliases].contains(title)) continue;
    return title;
  }
  // 한 줄짜리 메시지라면 날짜·시각·예매처를 지우고 남는 말이 제목입니다.
  for (final line in head) {
    final title = _leftover(line, site);
    if (title != null) return title;
  }
  return null;
}

/// "티켓오픈 안내"처럼 무엇의 공지인지 말해 주지 않는 줄인지.
bool _isHeading(String text) {
  final title = _cleanTitle(text);
  return title.length < 2 ||
      RegExp(r'^(안녕하세요|일시|장소|예매처|티켓\s*가격|공지|오픈|티켓)').hasMatch(title);
}

/// 말머리와 "티켓 오픈 안내" 같은 꼬리를 떼어 냅니다.
String _cleanTitle(String line) {
  var title = _trimMarks(line);
  for (var tag = _tag.firstMatch(title);
      tag != null;
      tag = _tag.firstMatch(title)) {
    // 줄 전체가 괄호로 묶여 있으면 괄호만 벗깁니다.
    title = tag.end < title.length ? title.substring(tag.end) : tag.group(1)!;
  }
  final quoted = _quoted.matchAsPrefix(title);
  if (quoted != null && quoted.end == title.length) title = quoted.group(1)!;
  title = _trimMarks(title)
      .replaceFirst(_noise, '')
      .replaceFirst(RegExp(r'\s*(티켓\s*오픈|선예매|일반예매)\s*$'), '');
  return _trimMarks(title)
      .replaceFirst(RegExp(r'^20\d{2}(년|학년도)?\s+(?=\S{2})'), '')
      .trim();
}

/// 앞뒤에 붙은 꾸밈 기호와 빈칸을 뗍니다.
String _trimMarks(String text) => text.replaceAll(
    RegExp(
        r'^[\s\-–—·•■□▶▷◆◇●○※★☆♥♡✔✅✨🎫📢🎟️:|]+|'
        r'[\s\-–—·•■□◀◁◆◇●○※★☆♥♡✔✅✨🎫📢🎟️:|]+$',
        unicode: true),
    '');

String? _leftover(String line, Site? site) {
  final now = DateTime.now();
  final cuts = [
    for (final d in _findDates(line, now)) (d.start, d.end),
    for (final t in _findTimes(line)) (t.start, t.end),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  var text = line;
  for (final (start, end) in cuts) {
    text = text.replaceRange(start, end.clamp(start, text.length), ' ');
  }
  text = text.replaceAll(_urlPattern, ' ');
  for (final name in [if (site != null) site.name, ...?site?.aliases]) {
    text = text.replaceAll(
        RegExp(RegExp.escape(name), caseSensitive: false), ' ');
  }
  text = text
      .replaceAll(
          RegExp(
              r'(\S*팬클럽)?\s*선\s*예매|일반\s*예매|(티켓|예매|판매)\s*(오픈|시작)|단독\s*판매|오픈|예매|에서|D-\d+|안내',
              caseSensitive: false),
          ' ')
      .replaceAll(RegExp(r'[!?~/|•·,()\[\]\-–—:]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final meaningful = RegExp(r'[가-힣A-Za-z]{2,}').hasMatch(text);
  final prefix = RegExp(r'^(문의|장소|일시|공연\s*일시|티켓\s*가격)').hasMatch(text);
  return meaningful && !prefix && text.length <= 40 ? text : null;
}
