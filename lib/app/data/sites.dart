import '../core/time/time_source.dart';
import '../core/timing/golden_timing.dart';

enum TicketCategory {
  show('공연'),
  sports('스포츠'),
  school('수강신청'),
  booking('예약'),
  shopping('쇼핑'),
  etc('기타');

  const TicketCategory(this.label);

  final String label;
}

/// 자주 쓰는 예매처.
///
/// 여기에 없는 곳도 주소만 넣으면 똑같이 쓸 수 있습니다. 목록은 이름으로 찾고,
/// 공지에서 예매처를 알아보고, 바로 열어 주기 위한 것입니다.
class Site {
  const Site(
    this.name,
    this.host, {
    required this.category,
    required this.color,
    this.url,
    this.aliases = const [],
    this.hosts = const [],
    this.formerly = const [],
    this.style = OpenStyle.reload,
    this.featured = false,
  });

  final String name;

  /// 시계를 재는 서버.
  final String host;
  final TicketCategory category;

  /// 이름표에 쓰는 색(ARGB).
  final int color;
  final String? url;
  final List<String> aliases;

  /// [host] 말고도 이 예매처로 봐야 하는 주소.
  final List<String> hosts;

  /// 지금은 [host]로 넘겨주기만 하는 옛 주소.
  final List<String> formerly;
  final OpenStyle style;

  /// 첫 화면에 먼저 보여줄 곳.
  final bool featured;

  SiteSource get source => SiteSource(host);

  Uri get link => Uri.parse(url ?? 'https://$host');

  /// 이름표에 적을 한두 글자.
  String get initial => name.substring(0, 1).toUpperCase();

  List<String> get addresses => [host, ...hosts, ...formerly];

  bool matchesHost(String other) => _under(addresses, other);

  bool hasLeft(String other) => _under(formerly, other);

  static bool _under(List<String> domains, String host) =>
      domains.any((d) => host == d || host.endsWith('.$d'));
}

const _show = TicketCategory.show;
const _sports = TicketCategory.sports;
const _school = TicketCategory.school;
const _booking = TicketCategory.booking;
const _shopping = TicketCategory.shopping;

const sites = <Site>[
  // 2026년 9월에 인터파크 티켓이 NOL로 합쳐졌습니다.
  Site('NOL 티켓', 'nol.yanolja.com',
      category: _show,
      color: 0xFF4154FF,
      url: 'https://nol.yanolja.com/ticket',
      aliases: ['인터파크', '인터파크티켓', 'NOL', '놀티켓', '놀 티켓', '놀인터파크', '야놀자', 'interpark'],
      hosts: ['yanolja.com', 'nol.com'],
      formerly: ['interpark.com'],
      style: OpenStyle.button,
      featured: true),
  Site('멜론티켓', 'ticket.melon.com',
      category: _show,
      color: 0xFF00C73C,
      aliases: ['멜론', '멜론 티켓', 'melon', 'melonticket'],
      hosts: ['tkglobal.melon.com'],
      style: OpenStyle.button,
      featured: true),
  Site('YES24 티켓', 'ticket.yes24.com',
      category: _show,
      color: 0xFF0A6CFF,
      aliases: ['예스24', '예스이십사', 'YES24', 'yes24'],
      hosts: ['yes24.com'],
      featured: true),
  Site('티켓링크', 'www.ticketlink.co.kr',
      category: _sports,
      color: 0xFFFA2828,
      aliases: ['티켓 링크', 'ticketlink'],
      hosts: ['ticketlink.co.kr'],
      featured: true),
  Site('쿠팡플레이', 'www.coupangplay.com',
      category: _sports,
      color: 0xFF1FA2FF,
      aliases: ['쿠팡 플레이', 'coupangplay'],
      hosts: ['coupangplay.com']),
  Site('예술의전당', 'www.sac.or.kr',
      category: _show,
      color: 0xFF9B2242,
      aliases: ['예술의 전당', 'sacticket'],
      hosts: ['sac.or.kr', 'sacticket.co.kr']),
  Site('LG아트센터', 'www.lgart.com',
      category: _show,
      color: 0xFFA50034,
      aliases: ['엘지아트센터', 'LG아트센터 서울'],
      hosts: ['lgart.com']),
  Site('CGV', 'www.cgv.co.kr',
      category: _show,
      color: 0xFFFB4357,
      aliases: ['씨지브이'],
      hosts: ['cgv.co.kr']),
  Site('롯데시네마', 'www.lottecinema.co.kr',
      category: _show,
      color: 0xFFED1C24,
      aliases: ['롯데 시네마'],
      hosts: ['lottecinema.co.kr']),
  Site('메가박스', 'www.megabox.co.kr',
      category: _show,
      color: 0xFF503396,
      hosts: ['megabox.co.kr']),
  Site('NOL 월드', 'world.nol.com',
      category: _show,
      color: 0xFF6A5CFF,
      aliases: ['NOL World', '글로벌 인터파크', 'globalinterpark'],
      hosts: ['globalinterpark.com']),
  Site('위버스샵', 'shop.weverse.io',
      category: _shopping,
      color: 0xFF00B8A9,
      aliases: ['위버스', 'weverse'],
      hosts: ['weverse.io']),
  Site('티켓피아', 't.pia.jp',
      category: _show,
      color: 0xFF0068B7,
      aliases: ['티켓 피아', 'チケットぴあ', 'ticket pia'],
      hosts: ['pia.jp']),
  Site('이플러스', 'eplus.jp',
      category: _show,
      color: 0xFFE60012,
      aliases: ['e+', 'eplus', 'イープラス']),
  Site('티켓마스터', 'www.ticketmaster.com',
      category: _show,
      color: 0xFF026CDF,
      aliases: ['ticketmaster'],
      hosts: ['ticketmaster.com']),
  Site('서울대 수강신청', 'sugang.snu.ac.kr',
      category: _school,
      color: 0xFF0F0F70,
      aliases: ['서울대', '서울대학교'],
      style: OpenStyle.strict),
  Site('고려대 수강신청', 'sugang.korea.ac.kr',
      category: _school,
      color: 0xFF8B0029,
      aliases: ['고려대', '고려대학교'],
      style: OpenStyle.strict),
  Site('중앙대 수강신청', 'sugang.cau.ac.kr',
      category: _school,
      color: 0xFF1F5FA8,
      aliases: ['중앙대', '중앙대학교'],
      style: OpenStyle.strict),
  Site('성균관대 수강신청', 'sugang.skku.edu',
      category: _school,
      color: 0xFF0C5C33,
      aliases: ['성균관대', '성균관대학교', '성대'],
      style: OpenStyle.strict),
  Site('경희대 수강신청', 'sugang.khu.ac.kr',
      category: _school,
      color: 0xFFA40F16,
      aliases: ['경희대', '경희대학교'],
      style: OpenStyle.strict),
  Site('한양대 포털', 'portal.hanyang.ac.kr',
      category: _school,
      color: 0xFF0E4A84,
      aliases: ['한양대', '한양대학교'],
      hosts: ['hanyang.ac.kr'],
      style: OpenStyle.strict),
  Site('코레일', 'www.korail.com',
      category: _booking,
      color: 0xFF0B5CAB,
      aliases: ['코레일톡', 'KTX', '레츠코레일', 'letskorail'],
      hosts: ['korail.com', 'letskorail.com']),
  Site('SRT', 'etk.srail.kr',
      category: _booking,
      color: 0xFF6B2C5B,
      aliases: ['에스알티', '수서고속철도'],
      hosts: ['srail.kr', 'srail.or.kr']),
  Site('네이버 예약', 'booking.naver.com',
      category: _booking,
      color: 0xFF03C75A,
      aliases: ['네이버예약', '네이버 예매', '네이버예매']),
  Site('국립공원 예약', 'reservation.knps.or.kr',
      category: _booking,
      color: 0xFF2E7D32,
      aliases: ['국립공원공단', '국립공원'],
      hosts: ['knps.or.kr']),
  Site('숲나들e', 'www.foresttrip.go.kr',
      category: _booking,
      color: 0xFF4C8C2B,
      aliases: ['숲나들이', '자연휴양림'],
      hosts: ['foresttrip.go.kr']),
  Site('서울 공공예약', 'yeyak.seoul.go.kr',
      category: _booking,
      color: 0xFF1C6FD1,
      aliases: ['서울시 공공서비스예약', '공공서비스예약']),
  Site('캐치테이블', 'app.catchtable.co.kr',
      category: _booking,
      color: 0xFFFF3D00,
      aliases: ['캐치 테이블', 'catchtable'],
      hosts: ['catchtable.co.kr']),
  Site('무신사', 'www.musinsa.com',
      category: _shopping,
      color: 0xFF2B2B2B,
      aliases: ['musinsa'],
      hosts: ['musinsa.com']),
  Site('29CM', 'www.29cm.co.kr',
      category: _shopping,
      color: 0xFF3A3A3A,
      aliases: ['이구'],
      hosts: ['29cm.co.kr']),
  Site('나이키', 'www.nike.com',
      category: _shopping,
      color: 0xFFFA5400,
      aliases: ['nike', 'SNKRS', '스니커즈'],
      hosts: ['nike.com']),
];

/// 주소의 호스트로 예매처를 찾습니다.
Site? siteForHost(String host) {
  final h = host.toLowerCase();
  for (final site in sites) {
    if (site.host == h) return site;
  }
  for (final site in sites) {
    if (site.matchesHost(h)) return site;
  }
  return null;
}

/// 옛 주소라면 지금 주소로 바꿉니다. 1.x에서 저장한 것과 직접 적은 것에 씁니다.
SiteSource currentSource(SiteSource source) {
  final site = siteForHost(source.host);
  return site != null && site.hasLeft(source.host) ? site.source : source;
}

/// 화면에 보여줄 이름.
String nameOfSource(TimeSource source) => switch (source) {
      final SiteSource s => siteForHost(s.host)?.name ?? s.authority,
      StandardSource() => '표준시',
      DeviceSource() => '기기 시계',
    };

/// 이름, 별명, 주소로 찾습니다. `ㅁㄹ`처럼 초성만 적어도 됩니다.
List<Site> searchSites(String query) {
  final q = _fold(query);
  if (q.isEmpty) return const [];
  int? rank(Site site) {
    final names = [site.name, ...site.aliases].map(_fold);
    if (names.any((n) => n.startsWith(q))) return 0;
    if (names.any((n) => n.contains(q))) return 1;
    if (site.addresses.any((h) => h.contains(q))) return 2;
    if (_onlyInitials.hasMatch(q) && _initials(_fold(site.name)).contains(q)) {
      return 3;
    }
    return null;
  }

  final hits = [
    for (final (i, site) in sites.indexed)
      if (rank(site) case final int r) (r * 1000 + i, site),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final hit in hits) hit.$2];
}

String _fold(String text) => text.toLowerCase().replaceAll(RegExp(r'\s'), '');

final _onlyInitials = RegExp(r'^[ㄱ-ㅎ]+$');

/// 한글 음절에서 첫소리만 뽑습니다.
String _initials(String text) => String.fromCharCodes(text.runes.map((c) =>
    c >= 0xAC00 && c <= 0xD7A3
        ? 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ'.codeUnitAt((c - 0xAC00) ~/ 588)
        : c));
