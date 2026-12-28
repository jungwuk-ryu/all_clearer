import 'dart:math' as math;

import 'moments.dart';

// ── 낱말 ─────────────────────────────────────────────────────

/// 표를 연다는 말.
final _openWords = RegExp(
    r'(예매|판매|신청|접수|예약|응모)\s*(시작|개시|기간|일시|일정)|오픈|선\s*예매|일반\s*예매|'
    r"예매\s*(일|가능|진행|예정)|예매\s*[:：]?\s*(?=['\d])|예매\s*!*\s*$|"
    r'수강\s*신청|발매|티켓팅|\bopen\b|on\s*sale|pre-?sale|general\s*sale|부터|🎫|🎟',
    caseSensitive: false);
final _strongOpenWords = RegExp(
    r'(티켓|예매|판매)\s*오픈|(예매|판매)\s*(시작|개시)|선\s*예매|일반\s*예매|예매\s*일|'
    r'수강\s*신청|오픈\s*일|ticket\s*open|pre-?sale|general\s*sale',
    caseSensitive: false);

/// 표를 여는 때가 아닌 다른 때를 가리키는 말.
final _otherWords = RegExp(
    r'(공연|경기)\s*(일시|기간|날짜|정보|시간|일정|일(?!반))|관람|오픈\s*회차|입장(?!권)|개막|'
    r'당첨|발표|취소(?!\s*표)|환불|배송|마감|종료(?!\s*(직\s*)?(후|이후))|까지|수령|'
    r'인증(?!\s*(회원|자|한|된|완료))|점검|운영\s*시간|영업|교환|배부|정정');

/// 전화를 받는 시간에 붙는 말.
final _asideWords = RegExp(r'문의|상담|고객\s*센터');

/// 표를 여는 때가 아닌 다른 때를 말하고 있는지.
bool speaksOfOther(String text) =>
    _otherWords.hasMatch(text) || _asideWords.hasMatch(text);

/// `공연 2월 20일`과 `2월 20일 오후 6시 공연`. 오픈이라는 말이 함께 있으면 공연 이름일
/// 수 있어 따로 봅니다.
final _showBefore =
    RegExp(r"(공연|경기)(은|는|이|가)?\s*[:：]?\s*(?=['\d]|$)");
final _showAfter = RegExp(r'^\s*(공연|경기)(?!장)');

/// 무엇의 때인지는 밝히지 않은 이름표. 공연일 때도 있고 오픈일 때도 있습니다.
final _vagueWords =
    RegExp(r'(?<!(오픈|예매|판매|신청|접수|응모)\s?)(일\s*시|날\s*짜)|🗓|📅|📆');

/// `선예매 인증`이나 `예매 취소`는 표를 연다는 말이 아닙니다.
final _aroundOpen = RegExp(
    r'(예매|오픈|신청)\s*(회원\s*)?(인증|당첨|결과|취소(?!\s*표)|마감|종료(?!\s*(직\s*)?(후|이후))|환불|정정)');

/// 공연장의 문이 열리는 시각. `OPEN 17:00 / START 18:00`
final _doors = RegExp(
    r'\bopen\b\s*[:：]?\s*\d{1,2}:\d{2}.{1,6}\b(start|show)\b|\bdoors?\b|도어\s*오픈|게이트\s*오픈',
    caseSensitive: false);

/// 같은 오픈을 누구에게 먼저 여는지 가르는 말.
final _turnWords =
    RegExp(r'팬\s*클럽|멤버[십쉽]|회원|일반|추가|잔여|\d\s*차(?!전)|학년|학번|재학생|신입생');

/// 이름표라고 볼 수 없는, 어디에나 붙는 말.
final _filler = RegExp(r'정각|부터|까지|에서|단독|판매|예매처|티켓|일시|일자|날짜|시간');

/// 소제목에 쓰는 말. 이것뿐이면 그 아래에 적힌 것을 통째로 소개하는 줄입니다.
final _headingWords = RegExp(
    r'티켓|예매|판매|신청|접수|수강|오픈|시작|일정|일시|일자|날짜|기간|시간|안내|공지|정보|'
    r'선예매|일반|추가|팬\s*클럽|멤버[십쉽]|회원|드립니다|및');

final _presale = RegExp(r'선\s*예매|pre-?sale', caseSensitive: false);
final _general = RegExp(r'일반\s*예매|일반\s*판매|general', caseSensitive: false);

/// 분명한 것부터.
final _labels = <(RegExp, String)>[
  (
    RegExp(r'(팬\s*클럽|멤버[십쉽]|membership|fan\s*club).{0,8}(선\s*예매|pre-?sale)',
        caseSensitive: false),
    '팬클럽 선예매'
  ),
  (_presale, '선예매'),
  (RegExp(r'선\s*오픈'), '선오픈'),
  (_general, '일반예매'),
  (RegExp(r'추가\s*(오픈|예매|판매)|잔여석'), '추가 오픈'),
];

/// 위의 것이 없을 때만 보는 것. 이름이 비어 있으면 적힌 그대로 씁니다.
final _hints = <(RegExp, String)>[
  (
    RegExp(r'[1-9]\s*차(?!전)|'
        r'(?:[1-6](?:\s*학년)?\s*[,/·~\-]\s*)*(?:[1-6]|전체)\s*학년'),
    ''
  ),
  (RegExp(r'팬\s*클럽|멤버[십쉽]'), '팬클럽'),
  (RegExp(r'일반\s*[:：]?\s*(?=\d|$)'), '일반예매'),
];

/// `■ 공연 정보`나 `[티켓 오픈]`처럼 아래 글을 소개하는 줄의 첫 글자.
final _headingMark = RegExp(r'^[■□▶▷●○◆◇★☆※【\[<〈《]');

/// 다른 말 없이 이것뿐인 소제목.
final _showHeading =
    RegExp(r'^[^가-힣A-Za-z0-9]*(공연|경기|일시|날짜|장소)[^가-힣A-Za-z0-9]*$');

/// 무엇의 때인지 말해 주는 글인지.
bool _tells(String text) =>
    _openWords.hasMatch(text) ||
    speaksOfOther(text) ||
    _showBefore.hasMatch(text);

bool _isWordy(String text) => RegExp(r'[가-힣A-Za-z]{2}').hasMatch(text);

// ── 여러 줄 ──────────────────────────────────────────────────

/// 빈 줄을 뺀 공지의 줄들.
class NoticeRows {
  /// 시각만 적힌 줄은 바로 윗줄의 날짜를 이어서 씁니다. 그 사이에 `일반예매` 같은
  /// 이름표만 적힌 줄은 끼어도 괜찮습니다.
  NoticeRows(List<String> texts, DateTime now) {
    WrittenDate? above, last;
    for (final text in texts) {
      if (text.isEmpty) continue;
      final line = NoticeLine(text, now, above: above, last: last);
      lines.add(line);
      if (line.dates.isNotEmpty) {
        above = last = line.dates.last;
      } else if (!line.borrowsDate && !line._introduces) {
        above = null;
      }
    }
  }

  final lines = <NoticeLine>[];

  /// 때를 먼저 적고 그 아랫줄에 `선예매`, `일반예매`를 적은 글인지.
  late final bool _labelsBelow = () {
    var above = 0, below = 0;
    for (var i = 1; i < lines.length; i++) {
      final a = lines[i - 1], b = lines[i];
      if (a._isLabel && b._isBare) above++;
      if (a._isBare && b._isLabel) below++;
    }
    return below > above;
  }();

  /// [row]번째 줄의 일정에 딸린 줄들의 처음과 끝. `■ 선예매`처럼 묶어 적은 글이면 그
  /// 묶음이고, 아니면 다음 일정이나 소제목이 나오기 전까지입니다.
  (int, int) _blockOf(int row) {
    final bullet = lines[row]._bullet;
    var start = row;
    for (var i = row - 1; i >= 0 && row - i <= 5; i--) {
      final line = lines[i];
      if (line.moments.isNotEmpty) break;
      if (line._isLabel ||
          _headingMark.hasMatch(line.text) && line._bullet != bullet) {
        start = i;
        break;
      }
    }
    final mark = start < row ? lines[start]._bullet : '';
    var end = row + 1;
    for (; end < lines.length && end - row <= 12; end++) {
      final line = lines[end];
      if (line.moments.isNotEmpty && (mark.isEmpty || line._isLabelled)) break;
      if (mark.isEmpty
          ? line._isLabel || _headingMark.hasMatch(line.text)
          : line._bullet == mark) {
        break;
      }
    }
    return (start, end);
  }

  /// [contexts]에 딸린 글을 지우고 남는 줄들.
  List<String> without(Iterable<NoticeContext> contexts) {
    final rest = [for (final line in lines) line.text];
    for (final c in contexts) {
      final (start, end) = _blockOf(c.row);
      for (var i = start; i < end; i++) {
        if (i != c.row) rest[i] = '';
      }
      final (low, high) = c._part;
      if (rest[c.row].isEmpty) continue;
      rest[c.row] =
          rest[c.row].replaceRange(low, high, ' ' * (high - low));
    }
    return rest;
  }

  /// [row]번째 줄을 소개하는 줄들. [bare]는 그 줄에 때만 적혀 있는지입니다.
  List<NoticeLine> _headingOf(int row, {required bool bare}) {
    if (bare && _labelsBelow && lines[row]._isBare) {
      return [
        if (row + 1 < lines.length && lines[row + 1]._isLabel) lines[row + 1],
      ];
    }
    final above = <NoticeLine>[];
    for (var i = row - 1; i >= 0 && row - i <= 12 && above.length < 3; i--) {
      final line = lines[i];
      if (line.moments.isNotEmpty) {
        // 이름표 없이 때만 적은 줄은 윗줄에 이어서 적은 것입니다.
        if (bare && line._tellsWhat) return [line];
        continue;
      }
      above.add(line);
      if (line._tellsWhat || _headingMark.hasMatch(line.text)) break;
    }
    return above;
  }
}

// ── 한 줄 ────────────────────────────────────────────────────

/// 공지의 한 줄. 적힌 일정을 찾고, 글의 어느 부분이 어느 일정의 말인지 나눕니다.
class NoticeLine {
  NoticeLine(this.text, DateTime now, {WrittenDate? above, WrittenDate? last})
      : dates = findDates(text, now, above: above, last: last) {
    moments = findMoments(text, dates, findTimes(text), above: above);
  }

  final String text;
  final List<WrittenDate> dates;
  late final List<Moment> moments;

  /// 윗줄의 날짜를 빌려 쓰는지.
  bool get borrowsDate => dates.isEmpty && moments.any((m) => m.date != null);

  late final bool _tellsWhat = _tells(text);

  /// 때를 적은 줄 곁에 붙는 이름표인지.
  bool get _introduces =>
      (_openWords.hasMatch(text) || _turnWords.hasMatch(text)) &&
      !speaksOfOther(text);

  late final bool _isLabel =
      moments.isEmpty && dates.isEmpty && text.length <= 20 && _introduces;

  /// `선예매`나 `일반예매`라고 밝힌 줄인지.
  bool get _isLabelled => _labels.any((l) => l.$1.hasMatch(text));

  /// 때만 적혀 있는지.
  late final bool _isBare = moments.isNotEmpty &&
      !_isWordy([
        for (final (i, m) in moments.indexed) ...[
          text.substring(i == 0 ? 0 : moments[i - 1].stop, m.start),
          if (i == moments.length - 1) text.substring(m.stop),
        ],
      ].join(' '));

  /// 줄 앞에 붙은 글머리표. 번호는 몇 번이든 같은 것으로 봅니다. 이것이 같은 줄끼리는
  /// 나란한 줄이지, 위의 줄이 아래의 줄을 소개하는 것이 아닙니다.
  late final String _bullet = switch (_bullets.firstMatch(text)) {
    final m? => m.group(1) ?? '1.',
    _ => '',
  };
  static final _bullets = RegExp(
      r'^\s*(?:([^가-힣A-Za-z0-9\s])|(?:\d{1,2}|[가-하])\s*[.)]\s*(?=[가-힣A-Za-z]))');

  /// 아래에 적힌 것을 통째로 소개하는 소제목인지. `■ 티켓오픈 일정`
  late final bool _isSection = moments.isEmpty &&
      dates.isEmpty &&
      !_isWordy(text.replaceAll(_headingWords, ' '));

  /// 짝이 맞는 괄호의 자리.
  late final Map<int, int> _pairs = () {
    const opens = '([【', closes = ')]】';
    final open = <int>[], pairs = <int, int>{};
    for (var i = 0; i < text.length; i++) {
      if (opens.contains(text[i])) {
        open.add(i);
        continue;
      }
      final kind = closes.indexOf(text[i]);
      if (kind < 0 || open.isEmpty || opens.indexOf(text[open.last]) != kind) {
        continue;
      }
      pairs[i] = open.last;
      pairs[open.removeLast()] = i;
    }
    return pairs;
  }();

  /// [i]에 있는 기호가 글을 얼마나 세게 나누는지. 0이면 나누지 않습니다.
  int _strength(int i) {
    String at(int j) => j < 0 || j >= text.length ? ' ' : text[j];
    bool digit(int j) => '0123456789'.contains(at(j));
    switch (text[i]) {
      case '/':
        return at(i - 1) == ' ' || at(i + 1) == ' ' ? 4 : 2;
      case '|' || ';' || '•' || '■' || '□' || '▶' || '▷' || '►' || '●' || '◆':
        return 4;
      case '.' || '!' || '?':
        return !digit(i - 1) && at(i + 1) == ' ' ? 4 : 0;
      case ',':
        return digit(i - 1) && digit(i + 1) ? 0 : 3;
      case '·':
        return 1;
    }
    return 0;
  }

  /// 이름표를 일정의 뒤에 적은 줄인지. `1월 6일 20시 선예매, 1월 8일 20시 일반예매`
  late final bool _trails = () {
    int weigh(String text, RegExp show) => _otherWords.hasMatch(text) ||
            show.hasMatch(text) ||
            [..._labels, ..._hints].any((l) => l.$1.hasMatch(text))
        ? 2
        : _openWords.hasMatch(text)
            ? 1
            : 0;
    var before = 0, after = 0, from = 0;
    for (final (i, m) in moments.indexed) {
      final to = i + 1 < moments.length ? moments[i + 1].start : text.length;
      final time = m.time;
      before += weigh(
          text.substring(from, m.start) +
              (time == null || time.start < m.start
                  ? ''
                  : text.substring(m.start, time.start)),
          _showBefore);
      after += weigh(text.substring(m.stop, to), _showAfter);
      from = m.stop;
    }
    return after > before;
  }();

  /// 일정마다 제 몫의 글이 시작되는 자리. 마지막은 줄의 끝입니다.
  late final List<int> _edges = [
    0,
    for (var i = 1; i < moments.length; i++)
      _edge(moments[i - 1], moments[i]),
    text.length,
  ];

  /// 이웃한 두 일정 사이의 글을 어디서 나눌지. 예매처를 늘어놓은 괄호 속의 쉼표에
  /// 속지 않도록, 괄호 속은 건너뜁니다.
  int _edge(Moment before, Moment after) {
    var from = before.stop, strength = 0;
    int? edge;
    for (var i = from; i < after.start; i++) {
      final pair = _pairs[i];
      if (pair != null) {
        // 뒤의 일정을 감싸는 괄호가 열리면 거기부터가 뒤의 말입니다.
        if (pair >= after.start) return i;
        if (pair > i) {
          i = pair;
          continue;
        }
        if (pair < before.stop) {
          from = i + 1;
          strength = 0;
          edge = null;
          continue;
        }
      }
      final s = _strength(i);
      if (s > strength || s > 0 && s == strength && _trails) {
        strength = s;
        edge = i;
      }
    }
    if (edge != null) return edge;
    if (_trails) return after.start;
    // 시각에 바로 붙은 토씨와 괄호까지가 앞의 말입니다.
    final gap = text.substring(from, after.start);
    return from + (_attached.matchAsPrefix(gap)?.end ?? 0);
  }

  static final _attached =
      RegExp(r'(?:\s*(?:정각|부터|까지|에|[~∼〜]|\([^()]*\)|\[[^\[\]]*\]))*');

  /// [i]번째 일정의 몫을 구분 기호로 나눈 조각들의 자리. 일정이 적힌 조각과, 그 왼쪽과
  /// 오른쪽의 조각들을 가까운 것부터 돌려줍니다.
  ((int, int), List<String> left, List<String> right) _pieces(int i) {
    final m = moments[i], low = _edges[i], high = _edges[i + 1];
    final cutsLeft = <int>[], cutsRight = <int>[];
    for (var p = m.start - 1; p >= low; p--) {
      final pair = _pairs[p];
      if (pair != null && pair < p) {
        p = math.max(pair, low);
      } else if (pair != null || _strength(p) > 0) {
        cutsLeft.add(p);
      }
    }
    for (var p = m.stop; p < high; p++) {
      final pair = _pairs[p];
      if (pair != null && pair > p) {
        p = math.min(pair, high);
      } else if (pair != null || _strength(p) > 0) {
        cutsRight.add(p);
      }
    }
    return (
      (
        cutsLeft.isEmpty ? low : cutsLeft.first + 1,
        cutsRight.isEmpty ? high : cutsRight.first,
      ),
      [
        for (final (k, cut) in cutsLeft.indexed)
          text.substring(
              k + 1 < cutsLeft.length ? cutsLeft[k + 1] + 1 : low, cut),
      ],
      [
        for (final (k, cut) in cutsRight.indexed)
          text.substring(
              cut + 1, k + 1 < cutsRight.length ? cutsRight[k + 1] : high),
      ],
    );
  }
}

// ── 맥락 ─────────────────────────────────────────────────────

/// 일정 하나를 둘러싼 말로, 그것이 표를 여는 때인지 가늠합니다.
class NoticeContext {
  NoticeContext(this._rows, this.row, int index, this._sellers)
      : _line = _rows.lines[row],
        _index = index {
    final m = _moment = _line.moments[index];
    final text = _line.text;
    final (low, high) = _part;
    final ((from, to), left, right) = _line._pieces(index);
    _after = text.substring(m.stop, to);
    // `~ 1월 7일까지`는 끝나는 때를 말할 뿐, 여는 때가 아니라는 뜻은 아닙니다.
    final own = text.substring(from, m.stop) +
        (m.stop > m.end
            ? _after.replaceFirst(_closed, ' ')
            : _after.replaceFirstMapped(
                _untilThen, (m) => m.group(1) == '부터' ? ' 부터 ' : ' '));

    final date = m.date, time = m.time;
    final inside = date == null || time == null || m.borrows
        ? ''
        : date.end <= time.start
            ? text.substring(date.end, time.start)
            : text.substring(time.end, date.start);
    var rest = '${text.substring(low, m.start)} $inside '
        '${text.substring(m.stop, high)}';
    for (final name in _sellers) {
      rest = rest.replaceAll(name, ' ');
    }
    rest = rest.replaceAll(zoneWords, ' ').replaceAll(_filler, ' ');
    _named = _isWordy(rest);
    _turns = _turnWords.hasMatch(text.substring(low, high));

    // 이름표를 앞에 적는 줄이면 왼쪽의 말이, 뒤에 적는 줄이면 오른쪽의 말이 설명합니다.
    // 반대쪽에서는 연다는 말만 듣습니다. `오후 8시 / 취소 수수료 있음`의 뒷말은 이
    // 일정의 것이 아닙니다.
    final (front, back) =
        _line._trails ? (right, left) : (left, right);
    String? near = _tells(own) ? own : null;
    near ??= front.where(_tells).firstOrNull;
    near ??= back.where(_openWords.hasMatch).firstOrNull;
    if (near == null) {
      String part(int i) =>
          text.substring(_line._edges[i], _line._edges[i + 1]);
      final earlier = [for (var i = index - 1; i >= 0; i--) part(i)];
      final later = [
        for (var i = index + 1; i < _line.moments.length; i++) part(i)
      ];
      final (first, second) =
          _line._trails ? (later, earlier) : (earlier, later);
      near = first.where(_tells).firstOrNull;
      // `2월 20일 18:00 올림픽홀 / 티켓오픈 1월 8일`의 앞쪽은 다른 것의 때입니다.
      if (!_named || _turns) {
        near ??= second.where(_openWords.hasMatch).firstOrNull;
      }
      _borrowed = near != null;
    }
    _about = near ?? own;
    final above = _rows._headingOf(row, bare: !_named);
    _heading = above.map((line) => line.text).join(' ');
    _underShow = above.any((line) => _showHeading.hasMatch(line.text));
    _inSection = above.length == 1 &&
        above.single._isSection &&
        _strongOpenWords.hasMatch(above.single.text) &&
        (_line._bullet.isEmpty || _line._bullet != above.single._bullet);
  }

  final NoticeRows _rows;

  /// 몇 번째 줄에 적힌 일정인지.
  final int row;
  final NoticeLine _line;
  final int _index;
  final List<RegExp> _sellers;
  late final Moment _moment;

  /// 이 일정을 설명하는 글과, 시각 바로 뒤에 적힌 글.
  late final String _about, _after;

  /// 같은 줄의 다른 일정에서 빌려 온 설명인지.
  bool _borrowed = false;

  /// 예매처 말고 다른 이름이 함께 적혀 있는지.
  late final bool _named;
  late final bool _turns;

  /// 이 줄을 소개하는 윗줄의 글과, 그것이 공연 정보의 소제목인지.
  late final String _heading;
  late final bool _underShow;

  /// `■ 예매 오픈`처럼 아래를 통째로 소개하는 소제목에 딸려 있는지.
  late final bool _inSection;

  (int, int) get _part => (_line._edges[_index], _line._edges[_index + 1]);

  /// 줄에서 이 일정의 몫인 글.
  String get own {
    final (low, high) = _part;
    return _line.text.substring(low, high);
  }

  /// 이 일정에 딸린 줄들. `일반예매 예매처 : …`처럼 다른 이름표를 단 줄은 뺍니다.
  Iterable<String> get block {
    final (start, end) = _rows._blockOf(row);
    final others = isPresale ? _general : _presale;
    return [
      for (final (i, line) in _rows.lines.indexed.take(end).skip(start))
        if (i != row &&
            (others.firstMatch(line.text)?.start ?? _far) >= _far)
          line.text,
    ];
  }

  /// 이름표는 줄의 이 앞에 답니다.
  static const _far = 8;

  /// 모두에게 열기 전에 먼저 여는 때인지.
  late final bool isPresale =
      RegExp('^(선예매|선오픈|팬클럽)').hasMatch(label ?? '');

  static final _closed = RegExp(r'^\s*(까지|마감|종료)');
  static final _untilThen =
      RegExp(r'^\s*(부터|[~∼〜])[^/|,;]{0,24}?(까지|마감|종료)');

  bool get _opens =>
      _openWords.hasMatch(_about) && !_aroundOpen.hasMatch(_about);

  /// 둘레의 말이 공연이나 마감 같은 다른 때라고 밝히고 있는지.
  bool get isOther =>
      speaksOfOther(_about) ||
      !_opens && (_showBefore.hasMatch(_about) || _showAfter.hasMatch(_after));

  /// 0보다 크면 표를 여는 때, 작으면 다른 때로 보입니다.
  int score(DateTime at, DateTime now) {
    final opens = _opens;
    final headed = _strongOpenWords.hasMatch(_heading);
    final weak = _borrowed && _named && !_turns;
    // 분명한 것끼리는 점수가 같습니다. 그러면 먼저 여는 것이 앞섭니다.
    var score = !opens
        ? 0
        : weak
            ? 2
            : _strongOpenWords.hasMatch(_about)
                ? 7
                : 4;
    // 제목은 이름표가 없거나 오픈의 이름표가 붙은 줄만 소개합니다. `별빛밴드 티켓오픈 안내`
    // 아래에 적혀 있어도 `2월 20일 올림픽홀`은 공연 날짜입니다.
    if (opens || _turns || !_named) {
      score = math.max(
          score,
          headed
              ? 7
              : _openWords.hasMatch(_heading)
                  ? 4
                  : 0);
    } else if (_inSection) {
      score = 4;
    }
    if (isOther) {
      score -= weak ? 3 : 6;
    } else if (!opens && _vagueWords.hasMatch(_about)) {
      score -= 3;
    }
    if (!opens &&
        !headed &&
        (_underShow || _otherWords.hasMatch(_heading))) {
      score -= 4;
    }
    if (_doors.hasMatch(_line.text)) score -= 10;
    if (_moment.closes) score -= 20;
    if (_moment.stop == _moment.end && _closed.hasMatch(_after)) score -= 8;
    if (at.isBefore(now)) score -= 5;
    return score;
  }

  /// `팬클럽 선예매`, `일반예매` 같은 이름표.
  late final String? label = _findLabel();

  String? _findLabel() {
    final (low, high) = _part;
    final m = _moment;
    // 제 몫의 글에서는 일정에 가장 가까운 것을 고릅니다.
    String? nearest(List<(RegExp, String)> labels) {
      String? best;
      var least = 1 << 20;
      for (final (pattern, name) in labels) {
        for (final match in pattern
            .allMatches(_line.text.substring(low, high))
            .take(20)) {
          final start = low + match.start, end = low + match.end;
          final gap = end <= m.start
              ? m.start - end
              : start >= m.stop
                  ? start - m.stop
                  : 0;
          if (gap >= least) continue;
          least = gap;
          best = _nameOf(name, match);
        }
      }
      return best;
    }

    final own = nearest(_labels);
    if (own != null) return own;
    final early = _presale.hasMatch(_heading);
    final both = early && _general.hasMatch(_heading);
    if (nearest(_hints) case final hint?) {
      // `■ 선예매` 아래의 `1차`
      return !early || both || hint == '일반예매'
          ? hint
          : hint == '팬클럽'
              ? '팬클럽 선예매'
              : '선예매 $hint';
    }
    for (final scope in [if (!_named) _about, if (!both) _heading]) {
      for (final (pattern, name) in [..._labels, ..._hints]) {
        final match = pattern.firstMatch(scope);
        if (match != null) return _nameOf(name, match);
      }
    }
    return null;
  }

  static String _nameOf(String name, RegExpMatch match) =>
      name.isEmpty ? match.group(0)!.replaceAll(' ', '') : name;
}
