import '../../data/sites.dart';
import '../time/time_source.dart';
import '../timing/kst.dart';
import '../timing/opening.dart';
import 'moments.dart';
import 'notice_line.dart';
import 'notice_seller.dart';
import 'notice_title.dart';

/// 공지에서 찾아낸 오픈 시각 하나.
class NoticeOpening {
  const NoticeOpening({
    required this.at,
    required this.score,
    this.label,
    this.guessed = false,
    this.seller,
  });

  final DateTime at;

  /// `팬클럽 선예매`, `일반예매` 같은 구분.
  final String? label;

  /// 오전·오후나 연도를 짐작으로 채웠는지. 화면에서 한 번 더 확인을 부탁합니다.
  final bool guessed;
  final int score;

  /// 이때 표를 파는 곳. 선예매와 일반예매를 다른 곳에서 팔기도 합니다.
  final NoticeSeller? seller;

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
    this.seller,
    this.category,
    this.captcha = false,
  });

  final String? title;

  /// 표를 파는 곳. 오픈이 여럿이면 맨 앞의 것을 파는 곳입니다.
  final NoticeSeller? seller;
  Site? get site => seller?.site;
  TimeSource? get source => seller?.source;
  Uri? get url => seller?.url;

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

  bool get isEmpty => !hasTime && title == null && seller == null;
}

/// 공지 한 편은 길어도 이 안에 다 들어옵니다.
const _longest = 20000;

/// 한 편에서 살펴볼 시각의 수와, 그 가운데 돌려줄 오픈의 수.
const _mostTimes = 80, _mostOpenings = 6;

/// `~` 뒤에 적힌 끝나는 때의 점수는 이보다 낮습니다.
const _hopeless = -12;

/// 예매 공지를 통째로 붙여넣으면 제목·예매처·오픈 시각을 찾아냅니다.
///
/// 공지에는 오픈 시각 말고도 공연 날짜, 예매 마감, 취소 기한 같은 날짜가 잔뜩 섞여
/// 있습니다. 날짜를 모두 뽑은 뒤 주변에 적힌 말을 보고 점수를 매겨 고릅니다.
Notice parseNotice(String raw, {required DateTime now}) {
  final text = _normalize(
      raw.length > _longest ? raw.substring(0, _longest) : raw);
  final lines = [
    for (final line in text.split('\n'))
      if (line.trim() case final l when l.isNotEmpty) l,
  ];
  final category = _findCategory(text);
  final sellers = SellerFinder(text, category);
  final rows = NoticeRows(lines, now);

  var found = _pick(_openingsIn(rows, sellers.names, now));
  final repeat = found.isEmpty ? _findRepeat(lines) : null;
  if (found.isEmpty && repeat == null) {
    found = _pick(_guessToday(rows, sellers.names, now));
  }
  if (found.length > _mostOpenings) found = found.sublist(0, _mostOpenings);

  // 선예매만 맡은 곳이 공지 전체의 예매처는 아닙니다.
  final presales = [
    for (final o in found)
      if (o.context.isPresale) o.context,
  ];
  final seller = (presales.isNotEmpty && presales.length < found.length
          ? sellers.find(rows.without(presales))
          : null) ??
      sellers.find(lines) ??
      _findClock(lines);
  final openings = [
    for (final o in found)
      NoticeOpening(
        at: o.at,
        score: o.score,
        label: o.label,
        guessed: o.guessed,
        seller: sellers.find([o.context.own]) ??
            sellers.find(o.context.block, sure: true) ??
            seller,
      ),
  ];
  final first = openings.isEmpty ? seller : openings.first.seller;

  return Notice(
    title: findTitle(lines,
        opensAt: found.firstOrNull?.context.row,
        sellers: sellers.names,
        now: now),
    seller: first,
    category: category ?? first?.site?.category,
    captcha: _captcha.hasMatch(text),
    openings: openings,
    repeat: repeat?.opening,
    repeatGuessed: repeat?.guessed ?? false,
  );
}

/// 글에서 찾은 시각 하나와 그 맥락.
class _Found {
  _Found(this.context, this.at, DateTime now, {required this.guessed})
      : score = context.score(at, now),
        label = context.label;

  final NoticeContext context;
  final DateTime at;
  final bool guessed;
  final int score;
  String? label;
}

/// 날짜와 시각이 모두 적힌 때를 찾습니다.
Iterable<_Found> _openingsIn(
    NoticeRows rows, List<RegExp> sellers, DateTime now) sync* {
  var left = _mostTimes;
  for (final (row, line) in rows.lines.indexed) {
    for (final (i, moment) in line.moments.indexed) {
      final date = moment.date, time = moment.time;
      if (date == null || time == null || moment.abroad) continue;
      if (left-- <= 0) return;
      final context = NoticeContext(rows, row, i, sellers);
      // 전화 상담 시간 같은 것에 윗줄의 날짜를 빌려주지 않습니다.
      if (line.borrowsDate && context.isOther) continue;
      var at = kst(date.year, date.month, date.day, time.hour, time.minute,
          time.second);
      // 오늘 아침에 "월요일 오후 8시"라고 적었으면 오늘이고, 밤에 적었으면 다음 주입니다.
      if (date.weekdayOnly && at.isBefore(now)) {
        at = at.add(const Duration(days: 7));
      }
      final found =
          _Found(context, at, now, guessed: date.guessed || time.guessed);
      // `금요일 19:30`은 연다는 말이 없으면 공연 시간표입니다.
      if (date.weekdayOnly && found.score <= 0) continue;
      yield found;
    }
  }
}

/// `오후 8시 티켓오픈!`처럼 날짜 없이 온 메시지. 다음에 올 그 시각으로 봅니다.
Iterable<_Found> _guessToday(
    NoticeRows rows, List<RegExp> sellers, DateTime now) sync* {
  if (rows.lines
      .any((l) => l.dates.isNotEmpty || _otherDay.hasMatch(l.text))) {
    return;
  }
  final today = now.inKst;
  var left = _mostTimes;
  for (final (row, line) in rows.lines.indexed) {
    for (final (i, moment) in line.moments.indexed) {
      final time = moment.time;
      if (time == null || moment.abroad || moment.closes) continue;
      if (left-- <= 0) return;
      var at = kst(today.year, today.month, today.day, time.hour, time.minute,
          time.second);
      if (at.isBefore(now)) at = at.add(const Duration(days: 1));
      final found = _Found(NoticeContext(rows, row, i, sellers), at, now,
          guessed: true);
      if (found.score > 0) yield found;
    }
  }
}

/// 같은 때를 하나로 합치고, 확실한 것부터 늘어놓습니다.
List<_Found> _pick(Iterable<_Found> found) {
  final byTime = <DateTime, _Found>{};
  for (final o in found) {
    final other = byTime[o.at];
    if (other == null || o.score > other.score) {
      byTime[o.at] = o;
      o.label ??= other?.label;
    } else {
      other.label ??= o.label;
    }
  }
  final picked = byTime.values.toList()
    ..sort((a, b) =>
        a.score != b.score ? b.score.compareTo(a.score) : a.at.compareTo(b.at));
  if (picked.isEmpty) return picked;
  // 확실한 후보가 있으면 공연 날짜처럼 보이는 것은 버립니다. 끝나는 때는 그것밖에 없을
  // 때만 남깁니다.
  final best = picked.first.score;
  return picked
    ..removeWhere((o) =>
        best > 0 && o.score <= 0 ||
        best == 0 && o.score < 0 ||
        best > _hopeless && o.score <= _hopeless);
}

/// 오늘이 아닌 날을 말하고 있는 글.
final _otherDay = RegExp(r'매\s*[주월달]|다음|이번|지난|\d\s*일\s*(전|뒤|후)|요일');

/// `매일 오전 10시`, `매시 정각`, `매분 0초`처럼 되풀이되는 오픈.
({RepeatOpening opening, bool guessed})? _findRepeat(List<String> lines) {
  for (final line in lines) {
    if (speaksOfOther(line)) continue;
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
    final time = findTimes(line).where((t) => t.start > daily).firstOrNull;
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
NoticeSeller? _findClock(List<String> lines) {
  for (final line in lines) {
    if (!line.startsWith('예매처')) continue;
    if (line.endsWith('표준시')) return const NoticeSeller(StandardSource());
    if (line.endsWith('기기 시계')) return const NoticeSeller(DeviceSource());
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

