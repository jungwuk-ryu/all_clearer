import 'dart:math' as math;

import '../../data/sites.dart';
import '../time/time_source.dart';
import '../timing/kst.dart';
import '../timing/opening.dart';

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

  /// 공연 날짜나 마감처럼 보이지만 이것밖에 없어서 남겨 둔 시각.
  bool get doubtful => score < 0;
}

/// 공지 한 편을 해석한 결과.
class Notice {
  const Notice({
    required this.openings,
    this.repeat,
    this.repeatGuessed = false,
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
  final TimeSource? source;

  /// 예매할 곳의 주소. 팬클럽이나 SNS의 주소는 담지 않습니다.
  final Uri? url;
  final TicketCategory? category;

  /// 보안문자가 나온다고 적혀 있는지. 예매처마다 "안심예매", "자동예매방지(CAPTCHA)"
  /// 같은 말로 공연 페이지에 적어 둡니다.
  final bool captcha;

  /// 오픈으로 보이는 시각들. 앞에 있을수록 확실합니다.
  final List<NoticeOpening> openings;

  /// `매일 10:00`처럼 되풀이되는 오픈. 날짜가 적힌 오픈이 없을 때만 채웁니다.
  final RepeatOpening? repeat;

  /// 되풀이되는 시각의 오전·오후를 짐작했는지.
  final bool repeatGuessed;

  bool get hasTime => openings.isNotEmpty || repeat != null;

  bool get isEmpty => !hasTime && title == null && source == null;
}

/// 공지 한 편은 길어도 이 안에 다 들어옵니다.
const _longest = 20000;

/// 한 편에서 살펴볼 시각의 수.
const _mostTimes = 80;

/// 예매 공지를 통째로 붙여넣으면 제목·예매처·오픈 시각을 찾아냅니다.
///
/// 공지에는 오픈 시각 말고도 공연 날짜, 예매 마감, 취소 기한 같은 날짜가 잔뜩 섞여
/// 있습니다. 날짜를 모두 뽑은 뒤 주변에 적힌 말을 보고 점수를 매겨 고릅니다.
Notice parseNotice(String raw, {required DateTime now}) {
  final text = _normalize(
      raw.length > _longest ? raw.substring(0, _longest) : raw);
  final lines = text.split('\n').map((l) => l.trim()).toList();

  final category = _findCategory(text);
  final seller = _findSeller(text, lines, category);
  final site = seller?.site;

  final found = <NoticeOpening>[];
  _Date? carried;
  var carriedFrom = -9;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.isEmpty) continue;
    if (found.length >= _mostTimes) break;
    final dates = _findDates(line, now);
    final times = _findTimes(line);
    final cuts = _findCuts(line, dates);
    bool follows(_Time time, _Date date) =>
        time.start >= date.end && time.start - date.end < 24;
    // `9PM 콘서트 1월 8일 오후 8시`의 9PM은 시각이 아니라 이름입니다. 뒤에 제 시각이
    // 따로 있는 날짜는 앞에 적힌 것과 짝짓지 않습니다.
    final alone = dates.isNotEmpty && !times.any((t) => follows(t, dates.first))
        ? dates.first
        : null;
    for (final time in times.take(_mostTimes)) {
      // 시각 바로 앞에 적힌 날짜가 짝입니다. 없으면 바로 윗줄의 날짜를 씁니다.
      _Date? date;
      for (final d in dates) {
        if (follows(time, d)) date = d;
      }
      if (date == null && alone != null) {
        final gap = alone.start - time.end;
        if (gap >= 0 && gap < 12) date = alone;
      }
      final start = math.min(date?.start ?? time.start, time.start);
      final end = math.max(date?.end ?? time.end, time.end);
      if (_isForeign(line, start, time.end)) continue;
      date ??= dates.isEmpty && i - carriedFrom <= 1 ? carried : null;
      if (date == null) continue;
      final context = _Context(lines, i, cuts, start, end, time.end);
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

  final repeat = openings.isEmpty ? _findRepeat(lines) : null;

  return Notice(
    title: _findTitle(lines, site),
    site: site,
    source: seller?.source ?? _findClock(lines),
    url: seller?.url,
    category: category ?? site?.category,
    captcha: _captcha.hasMatch(text),
    openings: openings.take(6).toList(),
    repeat: repeat?.opening,
    repeatGuessed: repeat?.guessed ?? false,
  );
}

/// `매일 오전 10시`, `매시 정각`, `매분 0초`처럼 되풀이되는 오픈.
({RepeatOpening opening, bool guessed})? _findRepeat(List<String> lines) {
  for (final line in lines) {
    if (_otherWords.hasMatch(line)) continue;
    if (_everyMinute.firstMatch(line) case final m?) {
      final second = int.parse(m.group(1)!);
      if (second > 59) continue;
      return (opening: RepeatOpening(RepeatUnit.minute, second), guessed: false);
    }
    if (_everyHour.firstMatch(line) case final m?) {
      final minute = int.parse(m.group(1) ?? '0');
      final second = int.parse(m.group(2) ?? '0');
      if (minute > 59 || second > 59) continue;
      return (
        opening: RepeatOpening(RepeatUnit.hour, minute * 60 + second),
        guessed: false,
      );
    }
    final daily = line.indexOf('매일');
    if (daily < 0) continue;
    final time = _findTimes(line).where((t) => t.start > daily).firstOrNull;
    if (time == null) continue;
    return (
      opening: RepeatOpening(
          RepeatUnit.day,
          (time.hour * 3600 + time.minute * 60 + time.second) %
              RepeatUnit.day.seconds),
      guessed: time.guessed,
    );
  }
  return null;
}

final _everyMinute = RegExp(r'매\s*분\s*(\d{1,2})\s*초');
final _everyHour = RegExp(
    r'매\s*시(?:간)?\s*(?:정각|(\d{1,2})\s*분(?:\s*(\d{1,2})\s*초)?)');

/// 예매처 대신 시계를 적어 보낸 티켓.
TimeSource? _findClock(List<String> lines) {
  for (final line in lines) {
    if (!line.startsWith('예매처')) continue;
    if (line.endsWith('표준시')) return const StandardSource();
    if (line.endsWith('기기 시계')) return const DeviceSource();
  }
  return null;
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

// 낱말의 처음에서만 찾습니다. 띄어쓰기 없는 긴 글에서 글자마다 다시 훑으면 몇 초가
// 걸립니다.
final _urlPattern = RegExp(
    r'''(https?://[^\s<>"'）)\]]+)|(?<![a-z0-9.\-])((?:[a-z0-9-]+\.)+(?:com|co\.kr|kr|net|io|jp|org)(?![a-z0-9-])(?:/[^\s<>"'）)\]]*)?)''',
    caseSensitive: false);

/// 주소 뒤에 붙은 문장 부호와 토씨.
final _urlTail =
    RegExp(r'[.,;:!?~·]+$|(?<=[\x21-\x7E])(에서|으로|에|로|을|를|은|는|이|가|와|과)$');

/// 예매하는 곳일 수 없는 주소. 소식을 전하거나, 글을 받거나, 다른 곳으로 넘겨줍니다.
const _elsewhere = [
  'instagram.com', 'twitter.com', 'x.com', 't.co', 'facebook.com', 'fb.com',
  'youtube.com', 'youtu.be', 'tiktok.com', 'threads.net', 'threads.com', //
  'kakao.com', 'cafe.naver.com', 'blog.naver.com', 'post.naver.com',
  'form.naver.com', 'cafe.daum.net', 'band.us', 'discord.gg', 'notion.site',
  'forms.gle', 'docs.google.com', 'maps.app.goo.gl', 'goo.gl', 'naver.me',
  'linktr.ee', 'litt.ly', 'bit.ly', 'me2.do', 'vo.la', 'han.gl', 'buly.kr',
];

Iterable<Uri> _linksIn(String line) sync* {
  for (final m in _urlPattern.allMatches(line)) {
    // 이메일 주소의 뒷부분은 사이트가 아닙니다.
    if (m.start > 0 && line[m.start - 1] == '@') continue;
    var found = m.group(0)!.replaceFirst(_urlTail, '');
    if (!found.toLowerCase().startsWith('http')) found = 'https://$found';
    final uri = Uri.tryParse(found);
    if (uri == null || !uri.host.contains('.')) continue;
    if (_elsewhere.any((h) => uri.host == h || uri.host.endsWith('.$h'))) {
      continue;
    }
    yield uri;
  }
}

/// 글에서 예매처를 알아보는 이름들. `NOL 티켓`과 `NOL티켓`은 같은 이름입니다.
final _siteNames = <(Site, RegExp)>[
  for (final site in sites)
    for (final name in {site.name, ...site.aliases})
      if (name.length > 2 || RegExp(r'[가-힣]{2}').hasMatch(name))
        (site, _nameIn(name)),
];

RegExp _nameIn(String name) {
  final word = name.split(' ').map(RegExp.escape).join(r'\s*');
  // technology 속의 nol은 예매처가 아닙니다.
  final latin = RegExp(r'[A-Za-z0-9]');
  final before = latin.hasMatch(name[0]) ? '(?<![A-Za-z0-9])' : '';
  final after =
      latin.hasMatch(name[name.length - 1]) ? '(?![A-Za-z0-9])' : '';
  return RegExp('$before$word$after', caseSensitive: false);
}

/// 표를 파는 곳이라고 못 박는 낱말.
final _sellerNouns = RegExp(r'(예매|판매|구매)\s*처');

/// 표를 살 자리로 이끄는 낱말.
final _sellerWords = RegExp(
    r'예매\s*(처|사이트|링크|페이지|주소|하기|바로)|(판매|구매)\s*처|(구매|신청|티켓)\s*(하기|주소|사이트|링크|페이지)');

final _onlyHere = RegExp(r'단독\s*(판매|예매)');

/// 표를 파는 곳이 아닌 이름과 주소에 붙는 낱말.
final _asideWords = RegExp(
    r'인증|가입|문의|설문|공식\s*(계정|채널|카페|팬|sns|인스타|유튜브)|인스타|트위터|유튜브|카페|블로그|팔로우',
    caseSensitive: false);

/// 글에서 주소가 있던 자리.
const _linkMark = '\u0001';

/// "티켓 링크: https://…"는 티켓링크가 아니라 표를 살 주소라는 말입니다.
final _ticketLink = RegExp('티켓\\s*링크\\s*[:：]?\\s*$_linkMark');

/// 공지에 나온 예매처 후보.
class _Seller {
  _Seller(this.source, this.site, this.at);

  final SiteSource source;

  /// 목록에 있는 곳이면.
  final Site? site;

  /// 처음 나온 자리. 점수가 같으면 먼저 나온 곳을 고릅니다.
  final int at;

  static const _never = -1000;
  int _named = _never;
  int _linked = _never;

  Uri? url;
  int _urlScore = _never;

  int get score =>
      math.max(_named, _linked) + (_named > 0 && _linked > 0 ? 3 : 0);

  void named(int score) => _named = math.max(_named, score);

  void linked(int score, Uri link, {required bool aside}) {
    _linked = math.max(_linked, score);
    if (aside) return;
    // 첫 화면보다는 그 공연의 페이지가 좋습니다.
    final fine = score + (link.path.length > 1 ? 3 : 0);
    if (fine <= _urlScore) return;
    _urlScore = fine;
    url = link;
  }
}

/// 공지에는 예매처 말고도 팬클럽, 기획사, 공연장의 이름과 주소가 함께 적혀 있습니다.
/// 무엇이라고 소개했는지를 보고 표를 파는 곳을 고릅니다.
_Seller? _findSeller(
    String text, List<String> lines, TicketCategory? category) {
  final names = [
    for (final entry in _siteNames)
      if (entry.$2.hasMatch(text)) entry,
  ];
  final sellers = <String, _Seller>{};

  // 파는 것이 다른 곳은 뒤로 미룹니다. 콘서트 공지의 위버스는 팬클럽입니다.
  int fits(Site site) {
    if (category == null) return 0;
    TicketCategory kind(TicketCategory c) =>
        c == TicketCategory.sports ? TicketCategory.show : c;
    return kind(site.category) == kind(category) ? 5 : -10;
  }

  var heading = '';
  for (final (i, line) in lines.indexed) {
    if (line.isEmpty) continue;
    final links = _linksIn(line).toList();
    final words = line.replaceAll(_urlPattern, _linkMark);
    final spots = [
      for (final (site, name) in names)
        for (final m in name.allMatches(words).take(4)) (site, m.start, m.end),
    ]..sort((a, b) =>
        a.$2 != b.$2 ? a.$2.compareTo(b.$2) : b.$3.compareTo(a.$3));

    // 이름이나 주소만 덩그러니 적힌 줄은 윗줄이 소개합니다.
    var rest = words;
    for (final (_, start, end) in spots.reversed) {
      if (end <= rest.length) rest = rest.replaceRange(start, end, ' ');
    }
    final bare = !RegExp(r'[가-힣A-Za-z]{2}').hasMatch(rest);
    if (!bare) heading = '';
    final about = '$heading $words';
    final aside = _asideWords.hasMatch(about);

    _Seller seller(SiteSource source, Site? site, int at) =>
        sellers.putIfAbsent(
            source.host, () => _Seller(source, site, i * _longest + at));

    var reached = 0;
    for (final (site, start, end) in spots) {
      // `NOL 월드` 속의 `NOL`은 따로 세지 않습니다.
      if (start < reached) continue;
      reached = end;
      final before = '$heading ${words.substring(0, start)}';
      final sells = _sellerNouns.hasMatch(before);
      if (!sells && _ticketLink.matchAsPrefix(words, start) != null) continue;
      seller(site.source, site, start).named(10 +
          fits(site) +
          (sells
              ? 100
              : aside
                  ? -6
                  : _sellerWords.hasMatch(before) || _onlyHere.hasMatch(line)
                      ? 100
                      : 0));
    }
    for (final link in links) {
      final site = siteForHost(link.host);
      final source = site?.source ?? SiteSource.tryParse('$link');
      if (source == null) continue;
      seller(source, site, line.length).linked(
        20 +
            (site == null ? -12 : fits(site)) +
            (aside
                ? -25
                : _sellerWords.hasMatch(about)
                    ? 100
                    : 0),
        link,
        aside: aside,
      );
    }
    if (!bare) heading = words;
  }
  final ranked = sellers.values.where((s) => s.score > 0).toList()
    ..sort((a, b) => a.score != b.score
        ? b.score.compareTo(a.score)
        : a.at.compareTo(b.at));
  return ranked.firstOrNull;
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
    RegExp(r'(이번|금|다다음|다음|차)\s*주\s*([월화수목금토일])(?:요일)?');
final _relativeMonth =
    RegExp(r'(이번\s*달|이\s*달|다음\s*달|내\s*달|오는)\s*(\d{1,2})\s*일');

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
  for (final m in _relativeMonth.allMatches(line)) {
    final today = now.inKst;
    final day = int.parse(m.group(2)!);
    final ahead = switch (m.group(1)![0]) {
      '이' => 0,
      '오' => day < today.day ? 1 : 0,
      _ => 1,
    };
    final month = DateTime.utc(today.year, today.month + ahead);
    add(month.year, month.month, day, m.start, m.end);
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
    final weeks = switch (m.group(1)) {
      '다다음' => 2,
      '다음' || '차' => 1,
      _ => 0,
    };
    final days = target - now.inKst.weekday + weeks * 7;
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

/// 맨 앞에 적힌 `9PM 콘서트`의 `9PM`은 시각이 아니라 이름일 수 있습니다.
final _nameLikeTime = RegExp(r'^\d{1,2}\s?[AP]M\s+(?=[가-힣A-Za-z])');

/// 한국과 다른 시각을 쓰는 곳. 일본(JST)은 시차가 없습니다.
const _zones = r'(?:[ECMP][SD]?T|GMT|UTC|BST|CES?T|SGT|HKT|AE[SD]T)(?![A-Za-z])|'
    r'(?:현지|미국|동부|서부|뉴욕|LA|런던|영국|유럽|중국|대만|홍콩|태국|싱가포르)\s*시[간각]';
final _zoneAfter = RegExp('\\s*[(\\[]?\\s*(?:$_zones)');
final _zoneBefore =
    RegExp('(?<![A-Za-z])(?:$_zones)\\s*[)\\]]?\\s*[:：]?\\s*\$');

/// `6AM EST`나 `현지시간 1월 8일 오전 6시`처럼 외국의 시각인지. [start]는 날짜까지
/// 합친 자리의 처음, [end]는 시각의 끝입니다.
bool _isForeign(String line, int start, int end) =>
    _zoneAfter.matchAsPrefix(line, end) != null ||
    _zoneBefore.hasMatch(line.substring(math.max(0, start - 16), start));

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
    r'공연\s*일시|공연\s*기간|공연\s*일(?!반)|일\s*시\s*:|관람|경기\s*(일|시간)|입장|개막|당첨|발표|취소|환불|배송|마감|종료|까지|수령|인증(?!\s*(회원|자|한|된|완료))|점검|문의|상담|운영\s*시간|교환|장소|티켓\s*배부');

/// `공연 2월 20일`. 오픈이라는 말이 함께 있으면 공연 이름일 수 있어 따로 봅니다.
final _showDate = RegExp(r"공연\s*[:：]?\s*(?=['\d])");

/// 같은 오픈을 누구에게 먼저 여는지 가르는 말.
final _turnWords = RegExp(r'팬\s*클럽|멤버[십쉽]|회원|일반|추가|잔여|\d\s*차');

/// 한 줄에 적힌 여러 일정을 나누는 자리. 날짜 속의 빗금은 아닙니다.
List<int> _findCuts(String line, List<_Date> dates) => [
      for (final m in RegExp(r'[/,|;·]').allMatches(line))
        if (!dates.any((d) => m.start >= d.start && m.start < d.end)) m.start,
    ];

final _labels = <(RegExp, String)>[
  (RegExp(r'(팬\s*클럽|팬클럽|멤버십|멤버쉽|membership)[^\n]{0,8}선\s*예매', caseSensitive: false), '팬클럽 선예매'),
  (RegExp(r'선\s*예매|pre-?sale', caseSensitive: false), '선예매'),
  (RegExp(r'일반\s*예매|일반\s*판매|general', caseSensitive: false), '일반예매'),
  (RegExp(r'추가\s*(오픈|예매|판매)|잔여석'), '추가 오픈'),
  (RegExp(r'([1-9])\s*차'), ''),
  (RegExp(r'팬\s*클럽|멤버[십쉽]'), '팬클럽'),
  (RegExp(r'일반\s*(?=[\d:：])'), '일반예매'),
];

/// 날짜와 시각 하나를 둘러싼 말.
class _Context {
  _Context(List<String> lines, int index, List<int> cuts, int start, int end,
      int timeEnd)
      : previous = _previous(lines, index),
        before = lines[index].substring(0, start),
        after = lines[index].substring(timeEnd) {
    final line = lines[index];
    final edges = [-1, ...cuts, line.length];
    String part(int i) => line.substring(edges[i] + 1, edges[i + 1]);
    final first = edges.lastIndexWhere((edge) => edge < start);
    final last = edges.indexWhere((edge) => edge >= end);
    own = line.substring(edges[first] + 1, edges[last]);

    // 한 줄에 여러 일정이 있으면 제 자리에 적힌 말만 봅니다. 거기에 날짜뿐이면 앞의
    // 말이, 앞에도 없으면 뒤의 말이 설명합니다.
    Iterable<String> near() sync* {
      yield own;
      for (var i = first - 1; i >= 0; i--) {
        yield part(i);
      }
      for (var i = last; i < edges.length - 1; i++) {
        yield part(i);
      }
    }

    about = near().where(_tells).firstOrNull ?? own;
    final rest = '${line.substring(edges[first] + 1, start)} '
        '${line.substring(end, edges[last])}';
    named = RegExp(r'[가-힣A-Za-z]{2}').hasMatch(rest);
  }

  static bool _tells(String part) =>
      _openWords.hasMatch(part) ||
      _otherWords.hasMatch(part) ||
      _showDate.hasMatch(part);

  /// 같은 줄에서 앞에 적힌 글과, 시각 뒤에 적힌 글.
  final String before, after;

  /// 쉼표나 빗금으로 나눈 제 자리의 글과, 이 일정을 설명하는 자리의 글.
  late final String own, about;

  /// 제 자리에 이름표가 따로 있는지.
  late final bool named;
  final String previous;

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

  int score(DateTime at, DateTime now) {
    var score = 0;
    final opens = _openWords.hasMatch(about);
    final other = _otherWords.hasMatch(about) ||
        !opens && _showDate.hasMatch(about);
    if (about != own && named && !_turnWords.hasMatch(own)) {
      // `응모 1월 2일 / 선예매 1월 6일`의 앞쪽처럼 다른 것일 수도 있습니다.
      if (opens) score += 2;
      if (other) score -= 3;
    } else {
      if (opens) score += 4;
      if (_strongOpenWords.hasMatch(about)) score += 3;
      if (other) score -= 6;
    }
    if (_strongOpenWords.hasMatch(previous)) score += 3;
    if (_otherWords.hasMatch(previous) && !opens) score -= 4;
    // "시작 ~ 끝" 가운데 끝에 적힌 시각은 오픈이 아닙니다.
    if (RegExp(r'[~∼〜–]\s*$').hasMatch(before.trimRight())) score -= 20;
    if (RegExp(r'^\s*(까지|마감|종료)').hasMatch(after)) score -= 8;
    if (at.isBefore(now)) score -= 5;
    return score;
  }

  String? get label {
    for (final scope in [own, if (!named) about, previous]) {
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
    final rest = title.replaceFirst(_nameLikeTime, '');
    if (_findTimes(rest).isNotEmpty || _isHeading(rest)) continue;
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
  final times = _findTimes(line);
  if (times.length > 1 && _nameLikeTime.hasMatch(line)) times.removeAt(0);
  final cuts = [
    for (final d in _findDates(line, now)) (d.start, d.end),
    for (final t in times) (t.start, t.end),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  var text = line;
  for (final (start, end) in cuts) {
    text = text.replaceRange(start, end.clamp(start, text.length), ' ');
  }
  text = text
      .replaceAll(_urlPattern, ' ')
      .replaceAll(RegExp('(?<![A-Za-z])(?:KST|한국\\s*시[간각]|$_zones)'), ' ');
  for (final name in [if (site != null) site.name, ...?site?.aliases]) {
    text = text.replaceAll(
        RegExp(RegExp.escape(name), caseSensitive: false), ' ');
  }
  text = text
      .replaceAll(
          RegExp(
              r'(\S{0,12}팬클럽)?\s*선\s*예매|일반\s*예매|(티켓|예매|판매)\s*(오픈|시작)|단독\s*판매|오픈|예매|에서|D-\d+|안내',
              caseSensitive: false),
          ' ')
      .replaceAll(RegExp(r'[!?~/|•·,()\[\]\-–—:]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final meaningful = RegExp(r'[가-힣A-Za-z]{2,}').hasMatch(text);
  final prefix = RegExp(r'^(문의|장소|일시|공연\s*일시|티켓\s*가격)').hasMatch(text);
  return meaningful && !prefix && text.length <= 40 ? text : null;
}
