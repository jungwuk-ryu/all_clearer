import 'package:allclearer/app/core/parse/notice_parser.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/data/sites.dart';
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
      '티켓오픈 모레 오전 9시 59분 59초': kst(2026, 12, 28, 9, 59, 59),
      '티켓오픈 2027년 1월 8일 （금） 오후 8：00': kst(2027, 1, 8, 20),
    };
    cases.forEach((text, expected) {
      expect(parse(text).openings.first.at, expected, reason: text);
    });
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
    expect(n.source!.host, 'booking.example.co.kr');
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

  test('빈 글은 빈 결과', () {
    expect(parse('').isEmpty, isTrue);
    expect(parse('ㅎㅎ').openings, isEmpty);
  });
}
