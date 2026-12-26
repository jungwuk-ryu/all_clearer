import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/data/sites.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> find(String query) =>
      [for (final site in searchSites(query)) site.name];

  test('이름, 별명, 주소, 초성으로 찾는다', () {
    expect(find('멜론').first, '멜론티켓');
    expect(find('인터파크').first, 'NOL 티켓');
    expect(find('예스24').first, 'YES24 티켓');
    expect(find('ticketlink').first, '티켓링크');
    expect(find('ㅁㄹㅌㅋ'), ['멜론티켓']);
    expect(find('ㅌㅋㄹㅋ'), ['티켓링크']);
    expect(find('ktx').first, '코레일');
  });

  test('띄어쓰기와 대소문자를 가리지 않는다', () {
    expect(find('놀 티 켓').first, 'NOL 티켓');
    expect(find('nOl').first, 'NOL 티켓');
  });

  test('앞에서부터 맞는 이름이 먼저 나온다', () {
    final names = find('티켓');
    expect(names.indexOf('티켓링크'), lessThan(names.indexOf('멜론티켓')));
  });

  test('빈 검색어와 모르는 이름은 비어 있다', () {
    expect(find('  '), isEmpty);
    expect(find('없는예매처'), isEmpty);
  });

  test('하위 주소도 같은 예매처로 본다', () {
    expect(siteForHost('tickets.interpark.com')?.name, 'NOL 티켓');
    expect(siteForHost('TICKET.MELON.COM')?.name, '멜론티켓');
    expect(siteForHost('m.ticketlink.co.kr')?.name, '티켓링크');
    expect(siteForHost('notmelon.com'), isNull);
    // 이름만 비슷한 주소에 속지 않습니다.
    expect(siteForHost('fakeyes24.com'), isNull);
  });

  test('옛 주소는 지금 주소로 잇는다', () {
    const old = SiteSource('tickets.interpark.com');
    expect(currentSource(old).key, 'site:nol.yanolja.com');
    expect(find('interpark.com').first, 'NOL 티켓');
    // 해외 예매처는 이름이 비슷해도 다른 곳입니다.
    const world = SiteSource('ticket.globalinterpark.com');
    expect(currentSource(world), same(world));
    const mine = SiteSource('sugang.example.ac.kr', port: 8443);
    expect(currentSource(mine), same(mine));
  });

  test('모르는 곳은 주소를 이름으로 쓴다', () {
    expect(nameOfSource(const SiteSource('sugang.example.ac.kr')),
        'sugang.example.ac.kr');
    expect(nameOfSource(const StandardSource()), '표준시');
  });

  test('주소가 겹치지 않는다', () {
    final hosts = [for (final site in sites) site.host];
    expect(hosts.toSet().length, hosts.length);
    for (final site in sites) {
      expect(siteForHost(site.host), same(site));
      expect(site.link.hasScheme, isTrue);
    }
  });
}
