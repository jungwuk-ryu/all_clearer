import 'moments.dart';
import 'notice_seller.dart';

/// `공연명 : 별빛밴드 콘서트`. `공 연 명`처럼 자간을 띄워 적기도 합니다.
final _titled = RegExp(
    r'^[^가-힣A-Za-z0-9]*(?:공\s*연|작\s*품|행\s*사|상\s*품|경\s*기)\s*(?:명|제\s*목)\s*[:：]?\s*(\S.*)$');
final _quoted = RegExp(r'[〈《「『<≪]([^〉》」』>≫\n]{2,60})[〉》」』>≫]');
final _tag = RegExp(r'^\s*[\[【(]([^\]】)]*)[\]】)]\s*');
final _noise = RegExp(
    r'(\d\s*차\s*)?(티켓|예매|판매|선예매|일반예매)?\s*(오픈|예매)?\s*(일정)?\s*(안내|공지|알림|사전\s*안내)\s*(드립니다)?\.?\s*$');
final _ticketTail = RegExp(
    r'\s*(\d\s*차\s*)?((티켓|예매|판매)\s*(오픈|예매)|선\s*예매|일반\s*예매|(\S{2,4}\s)?일정\s*및\s*예매|예매|ticket\s*open(ing)?)\s*(일정|일시)?\s*$',
    caseSensitive: false);

/// `별빛밴드 콘서트 | NOL 티켓`. 브라우저가 보내는 페이지의 제목은 사이트의 이름을
/// 이렇게 앞뒤에 붙입니다.
final _pageMark = RegExp(r'\s+[|ㅣ>\-–—:]\s+');
final _siteWords = RegExp(r'공지\s*사항|티켓|예매|홈');

/// `2027 별빛밴드 콘서트 티켓오픈 안내`. 예매처의 공지는 대개 제목을 이렇게 답니다.
final _announces = RegExp(
    r'\S.*(티켓|예매|판매)\s*오픈\s*(일정\s*)?(안내|공지|알림)?\s*(드립니다)?[.!]*$');

/// 공연 이름이 아니라 아래 글을 소개하거나 정보를 적은 줄.
final _headings = RegExp(
    r'^(안녕하세요|일시|일자|구분|장소|예매|공지|오픈|티켓|선\s*예매|일반\s*예매|notice\b|ticket|open\b|pre-?sale)|'
    r'^(공연|경기|콘서트|뮤지컬|연극|전시)$|^((공연|경기)\s*)?(일|일시|장소|기간|시간|정보|일정|날짜|가격|등급)\s*([:：]|$)|'
    r'^(관람|러닝|주최|주관|출연|문의|할인|좌석|유의|주의)[^:：]{0,8}([:：]|$)',
    caseSensitive: false);

/// 이런 말이 있으면 어디에 적혀 있든 이름입니다.
final _kinds = RegExp(
    r'콘서트|뮤지컬|연극|팬\s?미팅|팬\s?콘|페스티벌|리사이틀|음악회|오페라|발레|전시|투어|쇼케이스|'
    r'시리즈|플레이오프|개막전|수강\s*신청|concert|tour|festival|fan\s?meeting|showcase',
    caseSensitive: false);

/// 이름에 붙어 있어도 이름이 아닌 말.
final _ticketWords = RegExp(
    r'(\S{0,12}팬\s*클럽)?\s*선\s*예매|일반\s*예매|(팬\s*클럽|멤버[십쉽]|유료)?\s*회원|'
    r'팬\s*클럽|멤버[십쉽]|\d\s*차(?!전)|(\d|전체)\s*학년|'
    r'공연\s*(일시|일정|기간|날짜|시간|정보|일(?!반))|예매\s*처|단독|오픈|예매|티켓|판매|시작|'
    r'안내|공지|기간|일시|일정|날짜|접수|예약|응모|인증|(?<!수강\s?)신청|가능|대상|모두|'
    r'정각|부터|까지|에서|D-(\d+|day)|'
    r'매\s*주|\d+\s*일\s*전|\d+\s*월|[월화수목금토일]요일|ticket|open',
    caseSensitive: false);

/// 이름이 아니라 말의 끝이거나 도막인 것.
final _sentence = RegExp(r'((니|한|된|린|연)다|요|[은는을를]|바람|필수|주의)[.!~]*$');

/// 티켓에 적기 좋은 길이. 이보다 길면 〈〉로 묶인 이름만 씁니다.
const _shortTitle = 32;

/// 제목은 대개 이 안에 있습니다.
const _headLines = 8;

/// 맨 앞에 적힌 `9PM 콘서트`의 `9PM`은 시각이 아니라 이름일 수 있습니다.
final _nameLikeTime = RegExp(r'^\d{1,2}\s?[AP]M\s+(?=[가-힣A-Za-z])');

bool _isWordy(String text) => RegExp(r'[가-힣A-Za-z]{2}').hasMatch(text);

/// 공지의 제목을 찾습니다. [written]은 빈 줄을 뺀 글이고, [opensAt]은 오픈 시각이 적힌
/// 줄의 번호, [sellers]는 글에 나온 예매처의 이름들입니다.
String? findTitle(List<String> written,
    {required int? opensAt,
    required List<RegExp> sellers,
    required DateTime now}) {
  final lines = [for (final line in written) _withoutSite(line, sellers)];
  String? short(String text) {
    final title = _cleanTitle(text);
    return title.length >= 2 && title.length <= 70 ? title : null;
  }

  // 공연명이라고 적어 두었거나 "○○ 티켓오픈 안내"라고 적은 줄이 가장 분명합니다.
  // 둘 다 있으면 〈〉로 묶인 이름이 온전히 남아 있는 쪽을 씁니다.
  String? named, announced;
  for (final line in lines) {
    if (_titled.firstMatch(line) case final m?) {
      named ??= short(m.group(1)!);
    }
    if (announced == null &&
        line.length <= 80 &&
        _announces.hasMatch(line) &&
        findTimes(line).isEmpty) {
      final title = short(line);
      if (title != null && !_isHeading(title) && _isName(title)) {
        announced = title;
      }
    }
    if (named != null && announced != null) break;
  }
  final sure = [?named, ?announced];
  for (final title in [...sure.where(_quoted.hasMatch), ...sure]) {
    return _trimTitle(title);
  }

  // 화면을 통째로 복사한 글은 앞이 온통 메뉴입니다. 그럴 때는 오픈 시각의 바로 위도
  // 봅니다.
  final page = opensAt != null && opensAt > _headLines * 2;
  final head = lines.take(_headLines).toList();
  final near =
      page ? lines.sublist(opensAt - _headLines, opensAt) : const <String>[];

  // 공연 이름은 대개 〈〉로 묶여 있습니다. 누구의 공연인지까지 적혀 있으면 함께 씁니다.
  for (final line in [...near, ...head]) {
    final m = _quoted.firstMatch(line);
    if (m == null || _isHeading(m.group(1)!)) continue;
    final dated =
        findTimes(line).isNotEmpty || findDates(line, now).isNotEmpty;
    final whole = dated ? _leftover(line, sellers, now) : _cleanTitle(line);
    return _trimTitle(whole != null && whole.contains(m.group(0)!)
        ? whole
        : m.group(1)!.trim());
  }
  for (final line in [...near, ...head]) {
    if (urlPattern.hasMatch(line) && line.length < 80) continue;
    final title = short(line);
    if (title == null || _isHeading(title)) continue;
    final rest = title.replaceFirst(_nameLikeTime, '');
    if (findTimes(rest).isNotEmpty || _isHeading(rest)) continue;
    if (monthDay.hasMatch(title) || fullDate.hasMatch(title)) continue;
    if (!_isWordy(_withoutNames(title, sellers))) continue;
    if ((page || _sentence.hasMatch(title)) && !_kinds.hasMatch(title)) {
      continue;
    }
    return title;
  }
  // 한두 줄짜리 메시지라면 날짜·시각·예매처를 지우고 남는 말이 제목입니다.
  for (final line in lines.length > 3 ? const <String>[] : lines) {
    final title = _leftover(line, sellers, now);
    if (title != null) return title;
  }
  return null;
}

/// 누구의 무엇인지 알 만한 이름인지. "추가"나 "휠체어석"만으로는 알 수 없습니다.
bool _isName(String title) =>
    (_kinds.hasMatch(title) || _quoted.hasMatch(title) || title.contains(' ')) &&
    _isWordy(title.replaceAll(_ticketWords, ' '));

/// "티켓오픈 안내"처럼 무엇의 공지인지 말해 주지 않는 줄인지.
bool _isHeading(String text) {
  final title = _cleanTitle(text);
  return title.length < 2 || _headings.hasMatch(title);
}

/// `예스24 티켓`이나 `공지사항`처럼 사이트를 가리킬 뿐인 말을 뺍니다.
String _withoutNames(String text, List<RegExp> sellers) =>
    _without(sellers, text).replaceAll(_siteWords, ' ');

/// 페이지의 제목 앞뒤에 붙은 사이트의 이름을 뗍니다.
String _withoutSite(String line, List<RegExp> sellers) {
  bool isSite(String part) {
    final rest = _withoutNames(part, sellers);
    return rest != part && !_isWordy(rest) && !RegExp(r'\d').hasMatch(rest);
  }

  var text = line;
  while (true) {
    final marks = _pageMark.allMatches(text).toList();
    if (marks.isEmpty) return text;
    if (isSite(text.substring(marks.last.end))) {
      text = text.substring(0, marks.last.start);
    } else if (isSite(text.substring(0, marks.first.start))) {
      text = text.substring(marks.first.end);
    } else {
      return text;
    }
  }
}

/// 통째로 감싼 따옴표를 벗기고 짝이 없는 따옴표를 뗍니다. 브라우저는 고른 글을
/// 따옴표로 감싸 보냅니다.
String _unquote(String text) {
  const pairs = {'"': '"', '“': '”', '‘': '’'};
  if (text.length < 2) return text;
  final last = text.length - 1;
  if (pairs[text[0]] case final close?) {
    final at = text.indexOf(close, 1);
    if (at < 0) return text.substring(1).trim();
    if (at == last) return text.substring(1, last).trim();
  }
  for (final MapEntry(key: open, value: close) in pairs.entries) {
    if (text[last] == close && text.lastIndexOf(open, last - 1) < 0) {
      return text.substring(0, last).trim();
    }
  }
  return text;
}

/// 말머리와 "티켓 오픈 안내" 같은 꼬리를 떼어 냅니다.
String _cleanTitle(String line) {
  var title = _unquote(_trimMarks(line));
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
      .replaceFirst(_ticketTail, '');
  return _unquote(_trimMarks(title))
      .replaceFirst(RegExp(r'^20\d{2}(년|학년도)?\s+(?=\S{2})'), '')
      .trim();
}

/// 앞뒤에 붙은 꾸밈 기호와 빈칸을 뗍니다.
String _trimMarks(String text) => text.replaceAll(_marks, '');
final _marks = RegExp(
    r'^[^\p{L}\p{N}(\[【<〈《「『≪"“‘]+|[^\p{L}\p{N})\]】>〉》」』≫"”’.!?]+$',
    unicode: true);

/// 〈〉로 묶인 이름이 든 제목이 너무 길면, 뒤에 붙은 괄호와 도시부터 덜어 냅니다.
String _trimTitle(String title) {
  final m = _quoted.firstMatch(title);
  if (m == null) return title;
  for (final shorter in [
    title,
    title.replaceFirst(RegExp(r'\s*[(\[][^()\[\]]*[)\]]$'), ''),
    title.substring(0, m.end),
  ]) {
    if (shorter.length <= _shortTitle && shorter.length >= m.end) {
      return shorter.trim();
    }
  }
  return m.group(1)!.trim();
}

String _without(List<RegExp> names, String text) =>
    names.fold(text, (rest, name) => rest.replaceAll(name, ' | '));

/// 한 줄짜리 메시지에서 날짜·시각·예매처를 뺀 이름.
///
/// 이름은 대개 때보다 앞에 적습니다. 뒤에 남는 말은 "반드시 로그인" 같은 당부일 수 있어서,
/// 콘서트나 뮤지컬이라고 적혀 있거나 〈〉로 묶여 있을 때만 씁니다.
String? _leftover(String line, List<RegExp> sellers, DateTime now) {
  final times = findTimes(line);
  if (times.length > 1 && _nameLikeTime.hasMatch(line)) times.removeAt(0);
  final spots = [
    for (final d in findDates(line, now)) (d.start, d.end),
    for (final t in times) (t.start, t.end),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  if (spots.isEmpty) return null;

  String? longest(String text, {required bool sure}) {
    String? best;
    final pieces = _without(sellers, text)
        .replaceAll(urlPattern, ' | ')
        .replaceAll(zoneWords, ' ')
        .split(RegExp(r'[/|;!?:()\[\]【】~]|[,.](?!\d)|\s[\-–—]\s'));
    for (final piece in pieces) {
      if (sure && !_kinds.hasMatch(piece) && !_quoted.hasMatch(piece)) continue;
      final name = _unquote(_trimMarks(piece.replaceAll(_ticketWords, ' ')))
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (!_isWordy(name) || name.length > 40 || _headings.hasMatch(name)) {
        continue;
      }
      // 신문 기사의 `콘서트를 연다`는 이름이 아닙니다.
      if (_sentence.hasMatch(name)) continue;
      if (name.length > (best?.length ?? 0)) best = name;
    }
    return best;
  }

  final around = StringBuffer();
  var from = 0;
  for (final (start, end) in spots) {
    if (start > from) around.write('${line.substring(from, start)}|');
    if (end > from) from = end;
  }
  around.write(line.substring(from));
  return longest('$around', sure: true) ??
      longest(line.substring(0, spots.first.$1), sure: false);
}
