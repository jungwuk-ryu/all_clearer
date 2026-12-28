import 'dart:math' as math;

import '../../data/sites.dart';
import '../time/time_source.dart';

/// 공지에 적힌, 표를 파는 곳.
class NoticeSeller {
  const NoticeSeller(this.source, {this.site, this.url});

  final TimeSource source;

  /// 목록에 있는 곳이면.
  final Site? site;

  /// 예매할 곳의 주소. 팬클럽이나 SNS의 주소는 담지 않습니다.
  final Uri? url;
}

// ── 주소 ─────────────────────────────────────────────────────

// 낱말의 처음에서만 찾습니다. 띄어쓰기 없는 긴 글에서 글자마다 다시 훑으면 몇 초가
// 걸립니다.
final urlPattern = RegExp(
    r'''(https?://[^\s<>"'）)\]]+)|(?<![a-z0-9.\-])((?:[a-z0-9-]+\.)+(?:com|co\.kr|kr|net|io|jp|org)(?![a-z0-9-])(?:/[^\s<>"'）)\]]*)?)''',
    caseSensitive: false);

/// 브라우저에서 글을 골라 보내면 그 자리를 가리키는 말이 주소 뒤에 길게 붙습니다.
final _highlight = RegExp(r'#?:~:.*$');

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
  'url.kr', 'weverse.io',
];

/// 위에 적힌 곳 가운데 물건을 파는 방은 따로 있는 곳.
const _shopsThere = {'shop.weverse.io'};

Iterable<Uri> _linksIn(String line) sync* {
  for (final m in urlPattern.allMatches(line)) {
    // 이메일 주소의 뒷부분은 사이트가 아닙니다.
    if (m.start > 0 && line[m.start - 1] == '@') continue;
    var found =
        m.group(0)!.replaceFirst(_highlight, '').replaceFirst(_urlTail, '');
    if (!found.toLowerCase().startsWith('http')) found = 'https://$found';
    final uri = Uri.tryParse(found);
    if (uri == null || !uri.host.contains('.')) continue;
    if (!_shopsThere.contains(uri.host) &&
        _elsewhere.any((h) => uri.host == h || uri.host.endsWith('.$h'))) {
      continue;
    }
    yield uri;
  }
}

// ── 이름 ─────────────────────────────────────────────────────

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

/// 예매처의 이름을 딴 공연장. `예스24 원더로크홀`, `NOL 서경스퀘어`, `티켓링크 1975 씨어터`
final _hallTail = RegExp(
    r'\s?(스테이지|아트원|라이브\s?홀|원더로크|서경스퀘어|유니플렉스|씨어터|시어터|1975|라이브\s?아레나|홀|극장)');

/// 표도 팔지만 대개는 공연장의 이름으로 적히는 곳.
const _halls = {'www.sac.or.kr', 'www.lgart.com'};

/// 표를 파는 곳이라고 못 박는 낱말.
final _nouns = RegExp(r'(예매|판매|구매)\s*처');

/// 표를 살 자리로 이끄는 낱말. `예매 : 멜론티켓`의 쌍점은 파는 곳을 소개하지만,
/// `선예매 : 1월 6일 20:00 (위버스)`의 쌍점은 때를 소개합니다.
final _words = RegExp(
    r'예매\s*([:：](?=\D*$)|처|사이트|링크|페이지|주소|하기|바로)|(판매|구매)\s*처|'
    r'(구매|신청|티켓)\s*(하기|주소|사이트|링크|페이지)');

final _onlyHere = RegExp(r'단독\s*(판매|예매)');

/// 살 수 있는 사람을 가리는 낱말. `선예매 : 위버스 멤버십`은 어디서 파는지가 아니라
/// 누가 사는지를 적은 것입니다.
final _members = RegExp(r'선\s*예매|멤버[십쉽]|회원|팬\s*클럽');

/// 표를 파는 곳이 아닌 이름과 주소에 붙는 낱말.
final _asideWords = RegExp(
    r'인증|가입|문의|설문|공식\s*(계정|채널|카페|팬|sns|인스타|유튜브)|인스타|트위터|유튜브|카페|블로그|팔로우|'
    r'주최|주관|제작|후원|협찬',
    caseSensitive: false);

/// 글에서 주소가 있던 자리.
const _linkMark = '\u0001';

/// "티켓 링크: https://…"는 티켓링크가 아니라 표를 살 주소라는 말입니다.
final _ticketLink = RegExp('티켓\\s*링크\\s*[:：]?\\s*$_linkMark');

// ── 고르기 ───────────────────────────────────────────────────

/// 공지에 나온 예매처 후보.
class _Candidate {
  _Candidate(this.source, this.site, this.at);

  final SiteSource source;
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
class SellerFinder {
  SellerFinder(String text, this._category)
      : _sellsTickets = RegExp(r'예매|티켓').hasMatch(text),
        _names = [
          for (final entry in _siteNames)
            if (entry.$2.hasMatch(text)) entry,
        ];

  final TicketCategory? _category;
  final bool _sellsTickets;
  final List<(Site, RegExp)> _names;

  /// 글에 나온 예매처의 이름들.
  late final List<RegExp> names = [for (final (_, name) in _names) name];

  /// 파는 것이 다른 곳은 뒤로 미룹니다. 콘서트 공지의 위버스는 팬클럽입니다.
  int _fits(Site site) {
    final category = _category ?? (_sellsTickets ? TicketCategory.show : null);
    if (category == null) return 0;
    TicketCategory kind(TicketCategory c) =>
        c == TicketCategory.sports ? TicketCategory.show : c;
    return kind(site.category) == kind(category) ? 5 : -10;
  }

  /// [lines]에서 표를 파는 곳을 고릅니다. [sure]면 예매처라고 밝힌 곳만 봅니다.
  NoticeSeller? find(Iterable<String> lines, {bool sure = false}) {
    final found = <String, _Candidate>{};
    var heading = '', before = 0;
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final links = _linksIn(line).toList();
      final words = line.replaceAll(urlPattern, _linkMark);
      final spots = [
        for (final (site, name) in _names)
          for (final m in name.allMatches(words).take(4))
            (site, m.start, m.end),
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
      _Candidate candidate(SiteSource source, Site? site, int at) =>
          found.putIfAbsent(
              source.host, () => _Candidate(source, site, before + at));

      var reached = 0;
      for (final (site, start, end) in spots) {
        // `NOL 월드` 속의 `NOL`은 따로 세지 않습니다.
        if (start < reached) continue;
        reached = end;
        if (_hallTail.matchAsPrefix(words, end) != null) continue;
        final front = '$heading ${words.substring(0, start)}';
        final sells = _nouns.hasMatch(front);
        if (!sells &&
            (_halls.contains(site.host) ||
                _ticketLink.matchAsPrefix(words, start) != null)) {
          continue;
        }
        final fits = _fits(site);
        candidate(site.source, site, start).named(10 +
            fits +
            (sells
                ? _certain
                : aside
                    ? -6
                    : _onlyHere.hasMatch(line) ||
                            _words.hasMatch(front) &&
                                (fits > 0 || !_members.hasMatch(line))
                        ? _certain
                        : 0));
      }
      for (final link in links) {
        final site = siteForHost(link.host);
        final source = site?.source ?? SiteSource.tryParse('$link');
        if (source == null) continue;
        candidate(source, site, line.length).linked(
          20 +
              (site == null ? -12 : _fits(site)) +
              (aside
                  ? -25
                  : _words.hasMatch(about)
                      ? _certain
                      : 0),
          link,
          aside: aside,
        );
      }
      if (!bare) heading = words;
      before += line.length + 1;
    }
    final least = sure ? _certain - 20 : 0;
    final ranked = found.values.where((s) => s.score > least).toList()
      ..sort((a, b) => a.score != b.score
          ? b.score.compareTo(a.score)
          : a.at.compareTo(b.at));
    return switch (ranked.firstOrNull) {
      final best? =>
        NoticeSeller(best.source, site: best.site, url: best.url),
      null => null,
    };
  }

  /// 예매처라고 밝힌 곳에 더하는 점수.
  static const _certain = 100;
}
