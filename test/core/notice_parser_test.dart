import 'package:allclearer/app/core/parse/notice_parser.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/data/sites.dart';
import 'package:allclearer/app/data/ticket.dart';
import 'package:allclearer/app/ui/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 2026년 12월 26일 토요일 21시(한국 시간)
  final now = kst(2026, 12, 26, 21);
  Notice parse(String text) => parseNotice(text, now: now);

  test('선예매와 일반예매가 함께 있는 콘서트 공지', () {
    final n = parse('''
[티켓오픈안내] 2027 별빛밴드 단독 콘서트 〈첫 번째 궤도〉 티켓 오픈 안내

안녕하세요. 멜론티켓입니다.

■ 티켓 오픈 일정
- 팬클럽 선예매 : 2027년 1월 6일(수) 오후 8시 ~ 1월 7일(목) 오후 11시 59분
- 일반예매 : 2027년 1월 8일(금) 오후 8시

■ 공연 정보
공연일시 : 2027년 2월 20일(토) 오후 6시 / 21일(일) 오후 5시
장소 : 올림픽공원 KSPO DOME
예매 취소 마감 : 2027년 2월 19일(금) 오후 5시까지
https://ticket.melon.com/performance/index.htm?prodId=210000
''');
    expect(n.title, '별빛밴드 단독 콘서트 〈첫 번째 궤도〉');
    expect(n.site!.name, '멜론티켓');
    expect(n.category, TicketCategory.show);
    expect(n.url!.host, 'ticket.melon.com');
    expect(n.openings.map((o) => (o.label, o.at)), [
      ('팬클럽 선예매', kst(2027, 1, 6, 20)),
      ('일반예매', kst(2027, 1, 8, 20)),
    ]);
    expect(n.openings.every((o) => !o.guessed), isTrue);
  });

  test('연도와 오전·오후가 없는 짧은 메시지', () {
    final n = parse('내일 8시 인터파크 뮤지컬 예매 오픈!!');
    expect(n.openings.single.at, kst(2026, 12, 27, 20));
    expect(n.openings.single.guessed, isTrue);
    expect(n.site!.name, 'NOL 티켓');
  });

  test('수강신청 안내', () {
    final n = parse('''
2027학년도 1학기 수강신청 안내
수강신청: 2027.02.03.(수) 10:00 ~ 02.05.(금) 16:00
신청 주소: sugang.snu.ac.kr
''');
    expect(n.category, TicketCategory.school);
    expect(n.site!.name, '서울대 수강신청');
    expect(n.openings.first.at, kst(2027, 2, 3, 10));
    expect(n.title, contains('수강신청'));
  });

  test('날짜와 시각이 다른 줄에 있어도 짝을 짓는다', () {
    final n = parse('''
KBO 개막전 예매 일정
일반예매 오픈
3월 20일(토)
오전 11:00
티켓링크
''');
    expect(n.openings.first.at, kst(2027, 3, 20, 11));
    expect(n.openings.first.label, '일반예매');
    expect(n.site!.name, '티켓링크');
    expect(n.category, TicketCategory.sports);
  });

  test('다양한 표기를 읽는다', () {
    final cases = {
      '티켓오픈 2027-01-08 20:00': kst(2027, 1, 8, 20),
      '티켓오픈 2027/1/8 PM 8:00': kst(2027, 1, 8, 20),
      '티켓오픈 27.01.08(금) 8PM': kst(2027, 1, 8, 20),
      '티켓오픈 1/8(금) 20시': kst(2027, 1, 8, 20),
      '티켓오픈 1월 8일 금요일 저녁 7시 반': kst(2027, 1, 8, 19, 30),
      '티켓오픈 1월 8일 낮 12시': kst(2027, 1, 8, 12),
      '티켓오픈 1월 8일 정오': kst(2027, 1, 8, 12),
      '티켓오픈 1월 8일 자정': kst(2027, 1, 9),
      '티켓오픈 다음 주 금요일 오후 2시': kst(2027, 1, 1, 14),
      '티켓오픈 다다음주 수요일 오후 8시': kst(2027, 1, 6, 20),
      '티켓오픈 다다음 주 금요일 오후 2시': kst(2027, 1, 8, 14),
      '티켓오픈 이번 주 일요일 오후 2시': kst(2026, 12, 27, 14),
      '티켓오픈 다음 달 8일 오후 8시': kst(2027, 1, 8, 20),
      '티켓오픈 내달 8일(금) 20:00': kst(2027, 1, 8, 20),
      '티켓오픈 이달 30일 오후 8시': kst(2026, 12, 30, 20),
      '티켓오픈 모레 오전 9시 59분 59초': kst(2026, 12, 28, 9, 59, 59),
      '티켓오픈 2027년 1월 8일 （금） 오후 8：00': kst(2027, 1, 8, 20),
    };
    cases.forEach((text, expected) {
      expect(parse(text).openings.first.at, expected, reason: text);
    });
  });

  test('시각처럼 생긴 공연 이름에 속지 않는다', () {
    final n = parse('9PM 콘서트 1월 8일 오후 8시 티켓오픈 멜론티켓');
    expect(n.openings.single.at, kst(2027, 1, 8, 20));
    expect(n.title, '9PM 콘서트');
    expect(parse('9PM 겨울 콘서트 티켓오픈 안내\n티켓 오픈: 1월 8일(금) 오후 8시').title,
        '9PM 겨울 콘서트');
    // 시각을 날짜보다 먼저 적는 사람도 있습니다.
    expect(parse('8PM 1월 8일 티켓오픈').openings.single.at, kst(2027, 1, 8, 20));
    expect(parse('오후 8시, 1월 8일 예매 오픈').openings.single.at,
        kst(2027, 1, 8, 20));
  });

  test('외국 시각은 한국 시각으로 읽지 않는다', () {
    for (final text in [
      '티켓오픈 1월 8일 8PM KST / 6AM EST',
      '티켓오픈 1월 8일 6AM EST / 8PM KST',
      '티켓오픈 1월 8일 오후 8시 (KST), 오전 3시 (PST)',
      '티켓오픈 1월 8일 20:00(한국시간) / 11:00(GMT)',
      '티켓오픈 1월 8일 오후 8시 / 현지시간 1월 8일 오전 6시',
      '티켓오픈\nKST 1월 8일 오후 8시\nEST 1월 8일 오전 6시',
    ]) {
      expect(parse(text).openings.map((o) => o.at), [kst(2027, 1, 8, 20)],
          reason: text);
    }
    // 일본은 시차가 없습니다.
    expect(parse('티켓오픈 1월 8일 20:00 JST').openings.single.at,
        kst(2027, 1, 8, 20));
    expect(parse('티켓오픈 1월 8일 10AM EST').openings, isEmpty);
  });

  test('한 줄에 여러 일정이 있으면 하나씩 따로 본다', () {
    List<(String?, DateTime)> read(String text) =>
        [for (final o in parse(text).openings) (o.label, o.at)];
    expect(
        read('팬클럽 인증 1월 2일 오전 10시 ~ 1월 4일 오후 6시 / 선예매 1월 6일 오후 8시').first,
        ('선예매', kst(2027, 1, 6, 20)));
    expect(read('티켓오픈 1월 8일 오후 8시 / 공연 2월 20일 오후 6시'),
        [(null, kst(2027, 1, 8, 20))]);
    expect(read('공연일시 2월 20일 오후 6시, 1월 8일 오후 8시 일반예매 오픈'),
        [('일반예매', kst(2027, 1, 8, 20))]);
    expect(read('선예매 2027/1/6 20:00, 일반예매 2027/1/8 20:00'), [
      ('선예매', kst(2027, 1, 6, 20)),
      ('일반예매', kst(2027, 1, 8, 20)),
    ]);
    expect(read('1차 티켓오픈 1월 6일 오후 8시, 2차 티켓오픈 1월 8일 오후 8시'), [
      ('1차', kst(2027, 1, 6, 20)),
      ('2차', kst(2027, 1, 8, 20)),
    ]);
    // 이름표나 '오픈'이 쉼표 너머에 있어도 놓치지 않습니다.
    expect(read('일반예매, 1월 8일(금), 오후 8시'), [('일반예매', kst(2027, 1, 8, 20))]);
    expect(read('1월 8일(금) 오후 8시, 일반예매 오픈').single.$2, kst(2027, 1, 8, 20));
    expect(read('팬클럽 1월 6일 오후 8시, 일반 1월 8일 오후 8시 티켓오픈').map((o) => o.$2),
        unorderedEquals([kst(2027, 1, 6, 20), kst(2027, 1, 8, 20)]));
    expect(read('공연일시 : 2월 20일(토) 오후 6시 / 2월 21일(일) 오후 5시\n예매 오픈 1월 8일 20:00'),
        [(null, kst(2027, 1, 8, 20))]);
  });

  test('적힌 요일이 날짜와 다르면 확인을 부탁한다', () {
    expect(parse('티켓오픈 1월 8일(월) 오후 8시').openings.first.guessed, isTrue);
    expect(parse('티켓오픈 1월 8일(금) 오후 8시').openings.first.guessed, isFalse);
  });

  test('공연 날짜만 있으면 후보로만 남긴다', () {
    final n = parse('공연일시 : 2027년 2월 20일(토) 오후 6시');
    expect(n.openings.single.score, lessThanOrEqualTo(0));
  });

  test('목록에 없는 사이트도 주소로 알아본다', () {
    final n = parse('예매 오픈 1월 8일 20:00 https://booking.example.co.kr/event/3');
    expect(n.site, isNull);
    expect(n.source, SiteSource('booking.example.co.kr'));
  });

  test('이메일 주소나 가격을 사이트·날짜로 착각하지 않는다', () {
    final n = parse('문의 help@example.com / 티켓 가격 132,000원 / 비율 1.5');
    expect(n.url, isNull);
    expect(n.openings, isEmpty);
  });

  test('한 줄 메시지에서도 제목을 건진다', () {
    expect(parse('별빛밴드 콘서트 1월 8일 오후 8시 예매').title, '별빛밴드 콘서트');
    expect(parse('1.8(금) 오후 8시 티켓오픈 / 별빛밴드 콘서트 - 멜론티켓').title,
        '별빛밴드 콘서트');
    expect(parse('내일 8시 인터파크 뮤지컬 예매 오픈!!').title, '뮤지컬');
  });

  test('머리말이 아니라 공연 이름을 제목으로 삼는다', () {
    String? title(String head) =>
        parse('$head\n별빛밴드 겨울 콘서트\n티켓 오픈: 1월 8일 오후 8시').title;
    for (final head in [
      '[티켓오픈 안내]',
      '[티켓 오픈 안내]',
      '【티켓오픈안내】',
      '<선예매 안내>',
      '《티켓 오픈 일정 공지》',
      '★티켓오픈공지★',
      '📢 예매 안내드립니다.',
      '[공지]',
    ]) {
      expect(title(head), '별빛밴드 겨울 콘서트', reason: head);
    }
  });

  test('괄호와 꾸밈을 벗긴 이름', () {
    String? title(String head) => parse('$head\n티켓 오픈: 1월 8일 오후 8시').title;
    expect(title('[별빛밴드 겨울 콘서트]'), '별빛밴드 겨울 콘서트');
    expect(title('[티켓오픈안내] 별빛밴드 겨울 콘서트'), '별빛밴드 겨울 콘서트');
    expect(title('[단독판매] [서울] 별빛밴드 겨울 콘서트 티켓오픈 안내'), '별빛밴드 겨울 콘서트');
    expect(title('✨ 2027 별빛밴드 겨울 콘서트 ✨'), '별빛밴드 겨울 콘서트');
    expect(title('뮤지컬 〈겨울 정원〉 1차 티켓오픈 안내'), contains('겨울 정원'));
  });

  test('보안문자가 나오는 공연을 알아본다', () {
    bool captcha(String line) =>
        parse('별빛밴드 겨울 콘서트\n티켓 오픈: 1월 8일 오후 8시\n$line').captcha;
    expect(captcha('본 상품은 자동예매방지(CAPTCHA)가 적용된 상품입니다.'), isTrue);
    expect(captcha('※ 본 공연은 안심예매 서비스를 적용합니다. 예매에 참고 바랍니다.'), isTrue);
    expect(captcha('예매 시 보안 문자 입력 단계가 추가됩니다'), isTrue);
    expect(captcha('장소: 올림픽홀'), isFalse);
    expect(captcha('본 공연은 안심예매 서비스가 적용되지 않습니다.'), isFalse);
  });

  group('어디서 파는지', () {
    const when = '별빛밴드 겨울 콘서트\n티켓 오픈: 1월 8일(금) 오후 8시\n';
    void sells(String text, String? site, [String? url]) {
      final n = parse('$when$text');
      expect((n.site?.name, n.url?.toString()), (site, url), reason: text);
    }

    test('팬클럽이나 SNS의 주소를 예매 페이지로 삼지 않는다', () {
      sells('예매처: 멜론티켓\n공식 인스타그램 https://www.instagram.com/byeolbit',
          '멜론티켓');
      sells('예매처 : 멜론티켓\n팬클럽 선예매 인증: https://weverse.io/byeolbit/notice/1',
          '멜론티켓');
      sells('팬클럽 선예매 대상: 위버스 멤버십 https://weverse.io/byeolbit\n멜론티켓에서 만나요',
          '멜론티켓');
      sells('멤버십 인증\nhttps://forms.gle/abcd\n\n예매처\nYES24', 'YES24 티켓');
      sells('팬카페 https://cafe.naver.com/byeolbit\n(인터파크 단독판매)', 'NOL 티켓');
      sells('기획사 홈페이지 https://www.byeolbit-ent.co.kr\n예매처: 티켓링크', '티켓링크');
    });

    test('예매 주소가 있으면 그 공연의 페이지를 고른다', () {
      const page = 'https://ticket.melon.com/performance/index.htm?prodId=1';
      sells('공식 채널 https://weverse.io/byeolbit\n예매: $page', '멜론티켓', page);
      sells('멜론티켓 https://ticket.melon.com\n상세 $page', '멜론티켓', page);
      sells('▶ 팬클럽 인증 바로가기\nhttps://ticket.melon.com/fanclub\n'
          '▶ 예매하기\n$page', '멜론티켓', page);
      sells('자세한 내용은 $page에서 확인하세요.', '멜론티켓', page);
      sells('($page).', '멜론티켓', page);
    });

    test('목록에 없는 곳이라도 예매처라고 적혀 있으면 그곳이다', () {
      final n = parse('$when예매처: 부산문화회관 https://www.bscc.or.kr/show/3\n'
          '문의: 인터파크 1544-0000');
      expect(n.source, SiteSource('www.bscc.or.kr'));
      expect('${n.url}', 'https://www.bscc.or.kr/show/3');
    });

    test('여러 곳에서 팔면 먼저 적힌 곳', () {
      sells('예매처: YES24, 멜론티켓, NOL 티켓', 'YES24 티켓');
      sells('■ 예매처\n멜론티켓\nYES24', '멜론티켓');
    });

    test('다른 말 속에 섞인 이름에 속지 않는다', () {
      const yes = 'https://ticket.yes24.com/Perf/12345';
      sells('티켓 링크: $yes', 'YES24 티켓', yes);
      sells('주최: Byeol Technology', null);
      sells('좌석은 이 구역에서 고르세요', null);
      sells('NOL 월드 (해외 관객용)', 'NOL 월드');
      expect(parse('https://www.instagram.com/p/abc').isEmpty, isTrue);
    });
  });

  group('보낸 티켓을 붙여넣으면 같은 티켓이 된다', () {
    void roundTrip(Opening opening, {TimeSource? source}) {
      final ticket = Ticket(
        id: 't',
        title: '별빛밴드 겨울 콘서트',
        source: source ?? SiteSource('ticket.melon.com'),
        opening: opening,
      );
      final n = parse(shareText(ticket));
      expect(n.title, ticket.title);
      expect(n.source, ticket.source);
      expect(
          n.repeat ?? OnceOpening.at(n.openings.first.at), ticket.opening);
      expect(n.repeatGuessed, isFalse);
    }

    test('한 번', () {
      roundTrip(OnceOpening.at(kst(2027, 1, 8, 20)));
      roundTrip(OnceOpening.at(kst(2027, 1, 8, 9, 59, 30)));
      roundTrip(OnceOpening.at(kst(2027, 1, 9)),
          source: SiteSource('booking.example.co.kr'));
    });

    test('되풀이', () {
      for (final (unit, second) in [
        (RepeatUnit.day, 10 * 3600),
        (RepeatUnit.day, 20 * 3600 + 30 * 60 + 15),
        (RepeatUnit.day, 0),
        (RepeatUnit.hour, 0),
        (RepeatUnit.hour, 30 * 60),
        (RepeatUnit.hour, 5 * 60 + 7),
        (RepeatUnit.minute, 0),
        (RepeatUnit.minute, 45),
      ]) {
        roundTrip(RepeatOpening(unit, second));
      }
      roundTrip(RepeatOpening.onTheHour, source: const StandardSource());
    });
  });

  test('되풀이되는 오픈은 날짜가 없을 때만 고른다', () {
    expect(parse('선착순 쿠폰 매일 오전 10시 오픈').repeat,
        const RepeatOpening(RepeatUnit.day, 10 * 3600));
    expect(parse('선착순 쿠폰 매일 10시 오픈').repeatGuessed, isTrue);
    expect(parse('고객센터 문의: 매일 10:00~18:00').repeat, isNull);
    expect(parse('티켓 오픈 1월 8일 오후 8시\n현장 판매는 매일 10:00').repeat, isNull);
  });

  test('공연 날짜뿐이면 오픈인지 의심스럽다고 알린다', () {
    expect(parse('공연일시 : 2027년 2월 20일(토) 오후 6시').openings.single.doubtful,
        isTrue);
    expect(parse('1월 8일 오후 8시').openings.single.doubtful, isFalse);
  });

  test('아무리 길거나 이상한 글도 금방 읽는다', () {
    for (final text in [
      'a' * 60000,
      '-' * 60000,
      'a.' * 30000,
      '1/1 1:00 ' * 7000,
      '1월 1일 1:00,' * 5000,
      '멜론티켓' * 15000,
      '가' * 60000,
      '예매 ' * 20000,
      'https://ticket.melon.com/' * 2400,
      '1/1 1:00\n' * 7000,
    ]) {
      final watch = Stopwatch()..start();
      parse(text);
      printOnFailure('${text.substring(0, 12)}: ${watch.elapsedMilliseconds}ms');
      expect(watch.elapsedMilliseconds, lessThan(1500),
          reason: text.substring(0, 12));
    }
  });

  test('빈 글은 빈 결과', () {
    expect(parse('').isEmpty, isTrue);
    expect(parse('ㅎㅎ').openings, isEmpty);
  });
}
