import 'dart:math';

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

  test('자정은 어느 쪽인지 확인을 부탁한다', () {
    final midnight = parse('티켓오픈 1월 8일 자정').openings.single;
    expect((midnight.at, midnight.guessed), (kst(2027, 1, 9), true));
    for (final (text, at) in [
      ('티켓오픈 1월 8일 24:00', kst(2027, 1, 9)),
      ('티켓오픈 1월 8일 밤 12시', kst(2027, 1, 9)),
      ('티켓오픈 1월 8일 0시', kst(2027, 1, 8)),
      ('티켓오픈 1월 8일 00:00', kst(2027, 1, 8)),
    ]) {
      final o = parse(text).openings.single;
      expect((o.at, o.guessed), (at, false), reason: text);
    }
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

  /// 찾은 오픈들의 이름표와 시각.
  List<(String?, DateTime)> read(String text) =>
      [for (final o in parse(text).openings) (o.label, o.at)];

  /// 사람들이 붙여넣는 글은 저마다 다르게 생겼습니다. 어느 글이든 선예매는 1월 6일
  /// 20시, 일반예매는 1월 8일 20시에 열립니다.
  test('어떻게 늘어놓아도 선예매와 일반예매를 가려낸다', () {
    String two(int n) => '$n'.padLeft(2, '0');
    final formats = <String Function(int, int, String, int)>[
      (m, d, w, h) => '$m월 $d일($w) 오후 ${h - 12}시',
      (m, d, w, h) => '$m월 $d일($w) $h시',
      (m, d, w, h) => '$m월 $d일 ($w) 오후 ${h - 12}:00',
      (m, d, w, h) => '2027년 $m월 $d일 $w요일 오후 ${h - 12}시',
      (m, d, w, h) => '$m/$d($w) $h:00',
      (m, d, w, h) => '$m/$d ${h - 12}PM',
      (m, d, w, h) => '$m. $d.($w) $h:00',
      (m, d, w, h) => '${two(m)}.${two(d)}($w) $h:00',
      (m, d, w, h) => '2027.${two(m)}.${two(d)}($w) $h:00',
      (m, d, w, h) => '2027-${two(m)}-${two(d)} $h:00',
    ];
    final layouts = <String Function(String, String, String)>[
      (a, b, c) => '선예매 $a / 일반예매 $b',
      (a, b, c) => '선예매 : $a, 일반예매 : $b',
      (a, b, c) => '선예매 $a 일반예매 $b',
      (a, b, c) => '선예매 $a · 일반예매 $b',
      (a, b, c) => '$a 선예매 / $b 일반예매',
      (a, b, c) => '$a 선예매, $b 일반예매',
      (a, b, c) => '티켓오픈 $a (선예매) / $b (일반예매)',
      (a, b, c) => '티켓오픈: $a(선예매), $b(일반예매)',
      (a, b, c) => '선예매 $a | 일반예매 $b | 공연 $c',
      (a, b, c) => '공연 $c / 선예매 $a / 일반예매 $b',
      (a, b, c) => '선예매 $a, 일반예매 $b, 공연 $c',
      (a, b, c) => '티켓 오픈 일정\n선예매 $a\n일반예매 $b',
      (a, b, c) => '선예매 (멜론티켓, YES24) : $a\n일반예매 (멜론티켓, YES24) : $b',
      (a, b, c) => '선예매\n$a\n일반예매\n$b\n공연일\n$c',
      (a, b, c) => '$a\n선예매\n$b\n일반예매',
      (a, b, c) => '별빛밴드 콘서트\n■ 예매 일정\n선예매: $a\n일반예매: $b\n공연일시: $c',
      (a, b, c) => '별빛밴드 콘서트\n공연 날짜 : $c\n선예매: $a\n일반예매: $b',
      (a, b, c) => '별빛밴드 콘서트\n선예매: $a\n일반예매: $b\n$c KSPO DOME',
    ];
    for (final format in formats) {
      for (final layout in layouts) {
        final text = layout(format(1, 6, '수', 20), format(1, 8, '금', 20),
            format(2, 20, '토', 18));
        expect(read(text), [
          ('선예매', kst(2027, 1, 6, 20)),
          ('일반예매', kst(2027, 1, 8, 20)),
        ], reason: text);
      }
    }
  });

  test('예매처를 늘어놓은 쉼표에 속지 않는다', () {
    final opens = kst(2027, 1, 8, 20);
    for (final seller in ['멜론티켓', '멜론티켓, YES24', '멜론티켓/YES24', '멜론티켓 · YES24']) {
      for (final show in [
        '공연 날짜 : 2월 20일(토) 오후 6시',
        '일시 2월 20일(토) 오후 6시 / 장소 KSPO DOME',
        '2월 20일(토) 오후 6시 KSPO DOME',
        '날짜: 2027.02.20(토) 18:00',
      ]) {
        for (final line in [
          '티켓오픈($seller) : 1월 8일(금) 오후 8시',
          '티켓오픈 $seller 1월 8일(금) 20시',
          '티켓 오픈 일시 : 1월 8일(금) 오후 8시 ($seller)',
          '예매 오픈 : 2027.01.08(금) 20:00 $seller',
          '일반예매 1/8(금) 20:00 / $seller',
        ]) {
          final text = '별빛밴드 콘서트\n$line\n$show';
          expect(parse(text).openings.first.at, opens, reason: text);
          expect(parse(text).title, '별빛밴드 콘서트', reason: text);
        }
      }
    }
  });

  test('끝나는 때를 여는 때로 읽지 않는다', () {
    for (final text in [
      '선예매 1월 6일(수) 오후 8시 ~ 7일(목) 오후 6시',
      '선예매 1월 6일(수) 오후 8시 ~ 1월 7일(목) 오후 6시까지',
      '선예매 2027.01.06(수) 20:00 ~ 07(목) 18:00',
      '선예매 1월 6일(수) 오후 8시 ~ 익일 오후 6시',
      '선예매 1월 6일(수) 오후 8시부터 1월 7일(목) 오후 6시까지',
      '선예매 1월 6일(수) 오후 8시 ~ 11시 59분',
      '선예매 1/6(수) 20:00-23:59',
      '선예매 1/6(수) 20:00 - 1/7(목) 23:59',
    ]) {
      expect(read(text), [('선예매', kst(2027, 1, 6, 20))], reason: text);
    }
    expect(read('수강신청 : 2027. 1. 8.(금) 10:00 ~ 1. 12.(화) 18:00'),
        [(null, kst(2027, 1, 8, 10))]);
  });

  test('날짜 하나, 달 하나를 나눠 써도 짝을 찾는다', () {
    final both = [
      ('선예매', kst(2027, 1, 8, 14)),
      ('일반예매', kst(2027, 1, 8, 20)),
    ];
    for (final text in [
      '1월 8일(금)\n- 선예매 : 오후 2시\n- 일반예매 : 오후 8시',
      '티켓오픈 1월 8일(금)\n선예매 오후 2시\n일반예매 오후 8시',
      '1월 8일(금) 오후 2시 선예매 / 오후 8시 일반예매',
      '1월 8일(금) 선예매 오후 2시, 일반예매 오후 8시',
      '1월 8일(금) 선예매 오후 2시 ~ 오후 6시, 일반예매 오후 8시',
    ]) {
      expect(read(text), both, reason: text);
    }
    expect(read('선예매 1월 6일(수) 오후 8시, 일반예매 8일(금) 오후 2시'), [
      ('선예매', kst(2027, 1, 6, 20)),
      ('일반예매', kst(2027, 1, 8, 14)),
    ]);
    expect(read('티켓오픈 1/6 20:00 / 1/8 20:00'), [
      (null, kst(2027, 1, 6, 20)),
      (null, kst(2027, 1, 8, 20)),
    ]);
    expect(read('다음 주 일반예매 금요일 오후 8시'), [('일반예매', kst(2027, 1, 1, 20))]);
  });

  test('달 없이 적은 날은 다음에 올 그날이다', () {
    for (final text in [
      '티켓오픈 8일 금요일 오후 8시',
      '티켓오픈 8일(금) 20시',
      '금요일(8일) 오후 8시 티켓오픈',
    ]) {
      expect(read(text), [(null, kst(2027, 1, 8, 20))], reason: text);
    }
  });

  test('여러 번 나눠 여는 선예매', () {
    expect(
        read('■ 선예매\n- 1월 5일(화) 20:00\n- 1월 6일(수) 20:00\n'
            '■ 일반예매\n- 1월 8일(금) 20:00'),
        [
          ('선예매', kst(2027, 1, 5, 20)),
          ('선예매', kst(2027, 1, 6, 20)),
          ('일반예매', kst(2027, 1, 8, 20)),
        ]);
    expect(
        read('■ 선예매 일정\n- 1차 : 1월 5일(화) 20:00\n- 2차 : 1월 6일(수) 20:00\n'
            '■ 일반예매 일정\n- 1월 8일(금) 20:00'),
        [
          ('선예매 1차', kst(2027, 1, 5, 20)),
          ('선예매 2차', kst(2027, 1, 6, 20)),
          ('일반예매', kst(2027, 1, 8, 20)),
        ]);
  });

  test('시각 뒤에 이어지는 말을 시각으로 읽지 않는다', () {
    for (final text in [
      '티켓오픈 1월 8일 오후 8시 반드시 미리 로그인해 주세요',
      '티켓오픈 1월 8일 오후 8시 10분 전부터 대기열이 열립니다',
      '티켓오픈 1월 8일 오후 8시 5분 전 접속 필수',
      '티켓오픈 1. 8. 20:00',
      '지금 주목! 1월 8일 오후 8시 티켓오픈',
      '안내일정: 1월 8일 오후 8시 티켓오픈',
      '티켓오픈 2027-01-08T20:00:00+09:00',
    ]) {
      expect(read(text), [(null, kst(2027, 1, 8, 20))], reason: text);
    }
    expect(read('티켓오픈 1월 8일 오후 7시반부터').single.$2,
        kst(2027, 1, 8, 19, 30));
  });

  test('어느 나라의 시각인지 어떻게 적어도 한국 시각만 고른다', () {
    for (final text in [
      '티켓오픈 1월 8일 오후 8시(현지시간 오전 6시)',
      '티켓오픈 2027.01.08 20:00 (EST 06:00)',
      '티켓오픈 2027.01.08 KST 20:00 / EST 06:00 / PST 03:00',
      '티켓오픈 1월 8일 KST 20:00 EST 06:00',
      '티켓오픈 1월 8일 20:00 KST (06:00 EST)',
      '티켓오픈 1월 8일 오후 8시(한국) / 오후 7시(대만)',
      '티켓오픈 1월 8일 한국시간 20:00, 일본시간 20:00, 미국시간 06:00',
      'TICKET OPEN\n2027.01.08 (FRI) 8PM KST | 6AM EST | 3AM PST | 11AM GMT',
    ]) {
      expect(read(text), [(null, kst(2027, 1, 8, 20))], reason: text);
    }
  });

  test('공연장 문이 열리는 시각은 티켓 오픈이 아니다', () {
    expect(
        read('새벽라디오 콘서트\n'
            '일시 : 2027년 2월 20일(토) OPEN 17:00 / START 18:00\n'
            '예매 : 2027년 1월 8일(금) 20:00'),
        [(null, kst(2027, 1, 8, 20))]);
  });

  test('지난 선예매보다 다가올 일반예매를 앞에 둔다', () {
    expect(read('선예매 12월 20일(일) 오후 8시 / 일반예매 1월 8일(금) 오후 8시').first,
        ('일반예매', kst(2027, 1, 8, 20)));
  });

  test('학년마다 다른 날에 여는 수강신청', () {
    final n = parse('''
2027학년도 1학기 수강신청 일정 안내
1. 수강신청 기간
 - 4학년: 2027. 2. 8.(월) 10:00 ~ 23:59
 - 3학년: 2027. 2. 9.(화) 10:00 ~ 23:59
 - 1, 2학년: 2027. 2. 10.(수) 10:00 ~ 23:59
2. 장바구니 신청: 2027. 2. 1.(월) 10:00 ~ 2. 3.(수) 23:59
3. 수강신청 정정기간: 2027. 3. 2.(화) 10:00 ~ 3. 8.(월) 23:59
4. 문의: 학사지원팀 02-000-0000 (평일 09:00~18:00)
''');
    expect(n.title, '1학기 수강신청');
    expect(n.openings.map((o) => (o.label, o.at)), [
      ('4학년', kst(2027, 2, 8, 10)),
      ('3학년', kst(2027, 2, 9, 10)),
      ('1,2학년', kst(2027, 2, 10, 10)),
    ]);
  });

  group('예매처의 화면을 통째로 복사해도 알아본다', () {
    test('티켓오픈 공지', () {
      final n = parse('''
카테고리
마이페이지
홈
마이티켓
검색
새로고침
예매내역 확인
장르별 티켓
콘서트
뮤지컬
랭킹
오픈/공지
이용 안내
1:1 문의
로그인
최근 본 공연
판매중
연극 〈 저녁 식탁 〉
2026.11.02~2027.02.28
예스24스테이지 1관
예스24 티켓
검색
마이티켓
글로벌
티켓오픈
2027 창작가무극 <겨울 정원> 티켓오픈 안내
2026-12-24
예매하기
티켓오픈
2027-01-08(금) 오후 3:00
- 공 연 명 : 창작가무극
- 공 연 장 : 예술의전당 CJ 토월극장
- 공연기간 : 2027년 2월 20일(토) ~ 2월 28일(일)
- 공연시간 : 화,목,금 오후 7시 30분 / 수 오후 2시 30분, 7시 30분
※ 2월 24일(수) 14:30, 19:30 공연은 영상 촬영이 있습니다.
※ 티켓오픈 이전에 정원예술단 유료회원 및 예술의전당 유료회원 선예매가 있습니다.
〈선예매 안내〉
● 정원예술단 유료회원 선예매
- 일시 : 1월 6일(수) 14시 ~ 1월 7일(목) 11시
- 선예매 대상
신규가입자 : 2027년 1월 4일(월) 24시(자정)까지 가입한 유료회원
- 예매처 : 인터파크 웹/모바일 (일반 예매 페이지와 동일)
● 예술의전당 유료회원 선예매
- 일시 : 1월 7일(목) 오후 3시 ~ 1월 8일(금) 오전 11시
- 예매처 : 예술의전당 홈페이지
기획사 정보
주최: 정원예술단
이전글2027 연극 〈저녁 식탁〉 1차 티켓오픈 안내
다음글[시립교향악단] 겨울 콘서트 티켓 오픈 안내
전화1544-6399
Copyright ⓒ YES24 Corp. All Rights Reserved.
''');
      expect(n.title, '창작가무극 <겨울 정원>');
      expect(n.openings.map((o) => (o.label, o.at, o.seller?.site?.name)), [
        (null, kst(2027, 1, 8, 15), 'YES24 티켓'),
        ('선예매', kst(2027, 1, 6, 14), 'NOL 티켓'),
        ('선예매', kst(2027, 1, 7, 15), '예술의전당'),
      ]);
      expect(n.site!.name, 'YES24 티켓');
    });

    test('공연 상세 페이지', () {
      final n = parse('''
뮤지컬 〈겨울정원〉 내한공연 - 서울 (Musical THE WINTER GARDEN)
마이찜장바구니최근 본 상품
1/1
1/1
뮤지컬 〈겨울정원〉 내한공연 - 서울 (Musical THE WINTER GARDEN)
리뷰 3개
공지사항상품상세가격할인정보이용안내취소 및 환불규정장소리뷰관련 공연
일반 예매
내일 14:00D-12차티켓오픈
장소
세종문화회관 대극장
기간
2027.01.21 ~ 2027.03.20
시간
170분 (인터미션 20분 포함)
예매대기
NOL 머니 결제 시최대 1.5% 적립
오픈예정 안내
정원극장 선오픈 : 2026년 12월 27일(일) 오후 1시
NOL 티켓 오픈일 : 2026년 12월 27일(일) 오후 2시
티켓오픈 공연 기간: 2027년 2월 11일(목)~3월 1일(월)
''');
      expect(n.title, '뮤지컬 〈겨울정원〉 내한공연 - 서울');
      expect(n.site!.name, 'NOL 티켓');
      expect(n.openings.map((o) => o.at),
          [kst(2026, 12, 27, 14), kst(2026, 12, 27, 13)]);
      expect(n.openings.last.label, '선오픈');
    });

    test('사이트가 이름을 빠뜨린 공연명보다 온전한 제목을 고른다', () {
      expect(
          parse('뮤지컬 <두 겨울> - 대전 티켓오픈 안내\n티켓오픈 1월 8일 오후 4시\n'
                  '- 공연명: 뮤지컬  - 대전\n- 공연장소: 대전예술의전당 아트홀')
              .title,
          '뮤지컬 <두 겨울> - 대전');
    });
  });

  test('경기 일정과 예매 일정이 함께 있는 공지', () {
    final n = parse('''
KBO 플레이오프 예매 안내
○ 예매 오픈
 - 1·2차전 : 1월 8일(금) 14:00
 - 3·4차전 : 1월 9일(토) 14:00
○ 경기 일정
 - 1차전 : 1월 12일(화) 18:30 잠실
 - 2차전 : 1월 13일(수) 18:30 잠실
○ 예매처 : 티켓링크, 인터파크
''');
    expect(n.title, 'KBO 플레이오프');
    expect(n.site!.name, '티켓링크');
    expect(n.openings.map((o) => (o.label, o.at)),
        [(null, kst(2027, 1, 8, 14)), (null, kst(2027, 1, 9, 14))]);
  });

  test('영문 공지', () {
    final n = parse('''
[NOTICE] 2027 BYEOLBIT CONCERT Ticket Open
- FANCLUB PRE-SALE: Jan 6, 2027 (Wed) 8:00 PM ~ Jan 7 (Thu) 11:59 PM (KST)
- GENERAL SALE: January 8, 2027 (Fri) 8:00 PM (KST)
- SHOW: Feb 20, 2027 (Sat) 6:00 PM
''');
    expect(n.title, 'BYEOLBIT CONCERT');
    expect(n.openings.map((o) => (o.label, o.at)), [
      ('팬클럽 선예매', kst(2027, 1, 6, 20)),
      ('일반예매', kst(2027, 1, 8, 20)),
    ]);
  });

  test('응모와 인증보다 예매를 앞에 둔다', () {
    expect(
        read('팬클럽 선예매 인증 기간 : 1월 2일(토) 10:00 ~ 1월 4일(월) 18:00\n'
            '팬클럽 선예매 : 1월 6일(수) 20:00\n일반예매 : 1월 8일(금) 20:00'),
        [
          ('팬클럽 선예매', kst(2027, 1, 6, 20)),
          ('일반예매', kst(2027, 1, 8, 20)),
        ]);
    expect(
        read('응모 기간: 1월 2일(토) 10:00 ~ 1월 4일(월) 18:00\n'
                '당첨자 발표: 1월 5일(화) 14:00\n선예매: 1월 6일(수) 20:00')
            .first,
        ('선예매', kst(2027, 1, 6, 20)));
  });

  test('날짜가 없으면 다음에 올 그 시각으로 보고 확인을 부탁한다', () {
    // 지금은 토요일 밤 9시입니다.
    for (final (text, at) in [
      ('오후 8시 티켓오픈! 별빛밴드 콘서트 멜론티켓', kst(2026, 12, 27, 20)),
      ('밤 10시 선예매!!', kst(2026, 12, 26, 22)),
      ('금요일 오후 8시 티켓오픈', kst(2027, 1, 1, 20)),
      ('토요일 오후 8시 티켓오픈', kst(2027, 1, 2, 20)),
    ]) {
      final o = parse(text).openings.single;
      expect((o.at, o.guessed), (at, true), reason: text);
    }
    // 언제인지 알 수 없거나 표를 연다는 말이 아닌 글은 짐작하지 않습니다.
    for (final text in [
      '경기 7일 전 오전 11시 예매 오픈',
      '매주 월요일 오전 11시 예매 오픈',
      '공연시간 화~금 19:30 / 토요일 14:00, 19:00',
      '오늘도 수고했어요. 8시에 봐요',
      '고객센터 평일 09:00~18:00',
    ]) {
      expect(parse(text).openings.where((o) => !o.doubtful && o.score > 0),
          isEmpty, reason: text);
    }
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
    expect(parse('별빛밴드 1월 8일 오후 8시 멜론티켓 선예매').title, '별빛밴드');
    expect(parse('1월 8일(금) 오후 8시 / 뮤지컬 〈겨울정원〉 3차 티켓오픈').title,
        '뮤지컬 〈겨울정원〉');
    expect(parse('1월 8일 오후 8시 별빛밴드 〈첫 번째 궤도〉 티켓오픈').title,
        '별빛밴드 〈첫 번째 궤도〉');
    expect(parse('뮤지컬 〈9PM〉 티켓오픈 안내\n1월 8일 오후 8시').title, '9PM');
  });

  test('이름이 아닌 말을 제목으로 삼지 않는다', () {
    for (final text in [
      '선예매 1월 6일(수) 20:00, 일반예매 1월 8일(금) 20:00',
      '팬클럽 회원 선예매 1월 6일(수) 오후 8시 ~ 익일 오후 6시',
      '예매기간: 1월 8일(금) 오후 8시 ~ 매진 시까지',
      '티켓오픈 1월 8일(금) 오후 8시\n반드시 미리 로그인해 주세요',
      '티켓오픈(멜론티켓, YES24) : 1월 8일(금) 오후 8시',
      '접수기간 2027. 1. 8.(금) 10:00 ~ 1. 12.(화) 18:00',
      '선예매\n1월 6일(수) 20:00\n공연일\n2월 20일(토) 18:00\n공연장소\n예매처\n멜론티켓',
      '내일 8시 인터파크 뮤지컬 예매 오픈!!',
    ]) {
      expect(parse(text).title, isNull, reason: text);
    }
  });

  test('공연명이라고 적어 두었으면 그것이 제목이다', () {
    expect(
        parse('티켓오픈 안내\n티켓오픈일시 : 1월 8일(금) 오후 8시\n'
                '공연명 : 2027 별빛밴드 단독 콘서트')
            .title,
        '별빛밴드 단독 콘서트');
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

    test('선예매와 일반예매를 다른 곳에서 팔면 저마다의 예매처', () {
      List<String?> shops(String text) => [
            for (final o in parse(text).openings) o.seller?.site?.name,
          ];
      for (final text in [
        '선예매 1월 6일(수) 20:00 멜론티켓 / 일반예매 1월 8일(금) 20:00 YES24',
        '선예매(멜론티켓) : 1월 6일(수) 20:00\n일반예매(YES24) : 1월 8일(금) 20:00',
        '■ 선예매\n- 일시 : 1월 6일(수) 20:00\n- 예매처 : 멜론티켓\n'
            '■ 일반예매\n- 일시 : 1월 8일(금) 20:00\n- 예매처 : YES24',
        '■ 선예매\n- 예매처 : 멜론티켓\n- 일시 : 1월 6일(수) 20:00\n'
            '■ 일반예매\n- 예매처 : YES24\n- 일시 : 1월 8일(금) 20:00',
        '선예매\n1월 6일(수) 20:00\n예매처 : 멜론티켓\n'
            '일반예매\n1월 8일(금) 20:00\n예매처 : YES24',
      ]) {
        expect(shops(text), ['멜론티켓', 'YES24 티켓'], reason: text);
      }
      // 한 곳만 적혀 있으면 둘 다 거기서 팝니다.
      for (final text in [
        '선예매 1월 6일(수) 20:00\n일반예매 1월 8일(금) 20:00\n예매처 : 멜론티켓',
        '예매처 : 멜론티켓\n선예매 1월 6일(수) 20:00\n일반예매 1월 8일(금) 20:00',
        '선예매 1월 6일(수) 20:00 (멜론티켓)\n일반예매 1월 8일(금) 20:00',
        '팬클럽 선예매 1월 6일(수) 20:00 (위버스 인증 회원)\n'
            '일반예매 1월 8일(금) 20:00\n예매처 : 멜론티켓',
        // 위버스는 표를 사는 곳이 아니라 회원인지 가리는 곳입니다.
        '팬클럽 선예매 : 1월 6일(수) 20:00 (위버스)\n'
            '일반예매 : 1월 8일(금) 20:00\n예매처 : 멜론티켓',
        '선예매 : 위버스 멤버십 1월 6일(수) 20:00\n'
            '일반예매 : 1월 8일(금) 20:00\n예매처 : 멜론티켓',
        '선예매 : 1월 6일(수) 20:00 https://weverse.io/byeolbit/notice/1\n'
            '일반예매 : 1월 8일(금) 20:00\n예매처 : 멜론티켓',
      ]) {
        expect(shops(text), ['멜론티켓', '멜론티켓'], reason: text);
      }
    });

    test('위버스에서 직접 파는 것은 위버스샵이다', () {
      sells('예매처 : 위버스샵', '위버스샵');
      sells('예매 : 위버스', '위버스샵');
      sells('예매하기 https://shop.weverse.io/ko/shop/KRW/artists/1/sales/2',
          '위버스샵', 'https://shop.weverse.io/ko/shop/KRW/artists/1/sales/2');
    });

    test('공연장의 이름은 예매처가 아니다', () {
      for (final hall in [
        '장소: 예스24 원더로크홀',
        '장소: YES24 라이브홀',
        '예스24아트원 1관',
        'NOL 서경스퀘어 스콘 2관',
        '티켓링크 1975 씨어터',
        '공연장소: 대전예술의전당 아트홀',
        '예술의전당 콘서트홀',
        '주최: 인터파크씨어터',
      ]) {
        sells(hall, null);
        sells('$hall\n예매처: 멜론티켓', '멜론티켓');
      }
      sells('예매처: 예술의전당 홈페이지', '예술의전당');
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

  group('브라우저가 보낸 글', () {
    const link = 'https://ticket.yes24.com/Notice';

    test('고른 글을 감싼 따옴표와 그 자리를 가리키는 주소를 벗긴다', () {
      final n = parse('"별빛밴드 콘서트 〈첫눈〉 티켓오픈 안내\n'
          '티켓오픈일시 : 2027년 1월 8일(금) 오후 8시"\n'
          ' $link#:~:text=%EB%B3%84,8%EC%8B%9C');
      expect(n.title, '별빛밴드 콘서트 〈첫눈〉');
      expect(n.openings.single.at, kst(2027, 1, 8, 20));
      expect('${n.url}', link);

      expect(parse('"별빛밴드 콘서트"\n1월 8일(금) 20:00').title, '별빛밴드 콘서트');
      expect(parse('“첫눈” 별빛밴드 콘서트 티켓오픈 안내').title, '“첫눈” 별빛밴드 콘서트');
    });

    test('페이지의 제목에서 사이트의 이름을 뗀다', () {
      for (final (page, title) in [
        ('별빛밴드 콘서트 〈첫눈〉 - 멜론티켓', '별빛밴드 콘서트 〈첫눈〉'),
        (
          '뮤지컬 〈겨울정원〉 내한공연 - 서울 (Musical WINTER) 뮤지컬 일정 및 예매 | NOL(야놀자)',
          '뮤지컬 〈겨울정원〉 내한공연 - 서울'
        ),
        ('예스24 티켓 | 공지사항 | 2027 연극 <겨울정원> 티켓오픈 안내', '연극 <겨울정원>'),
        ('예스24 티켓', null),
        ('멜론 티켓', null),
      ]) {
        expect(parse('$page\n$link').title, title, reason: page);
      }
    });

    test('기간만 적힌 줄을 제목으로 쓰지 않는다', () {
      expect(parse('팬클럽 선예매 인증 기간 : 1월 4일 ~ 1월 6일 위버스').title, isNull);
    });
  });

  test('어떤 글을 붙여넣어도 멈추지 않는다', () {
    const pieces = [
      '1월 8일(금)', '1/8', '1. 8.(금)', '01.08', '2027.01.08', "'27.1.8", //
      '8일 금요일', '7(목)', '다음 주 금요일', '매주', '매일', '매분 30초', '오늘',
      'Jan 8, 2027', '2월 30일', '13/45', '오후 8시', '20:00', '8PM', '자정',
      '24시(자정)', '자정(00:00)', '8시 반', '8시 10분 전', '25:99', '9:00', //
      '~', '-', '/', '|', ',', '·', '(', ')', '[', ']', '〈', '〉', '<', ':', '.',
      '\n', '\n', '\n- ', '\n■ ', '\n● ', '\n1. ', '\n가. ', ' ', '\t',
      '선예매', '일반예매', '팬클럽', '티켓오픈', '예매', '부터', '까지', '마감', //
      '공연일시', '일시', '장소', '문의', '예매처', '1차', '3·4학년', '수강신청',
      'KST', 'EST', '현지시간', '(태국)', 'UTC+9', '멜론티켓', 'YES24', '위버스',
      '예술의전당', 'https://ticket.melon.com/a?b=1', 'a@b.com', '별빛밴드',
      '콘서트', '뮤지컬 〈겨울정원〉', '안내', '99,000원', '1544-0000', '🎫', '０１',
    ];
    final random = Random(8);
    for (var i = 0; i < 1500; i++) {
      final text = [
        for (var n = 1 + random.nextInt(i % 10 == 0 ? 100 : 24); n > 0; n--)
          pieces[random.nextInt(pieces.length)] +
              (random.nextBool() ? ' ' : ''),
      ].join();
      printOnFailure(text);
      final n = parse(text);
      expect(n.openings.length, lessThanOrEqualTo(6));
      expect(n.title, isNot(''));
    }
  });

  test('빈 글은 빈 결과', () {
    expect(parse('').isEmpty, isTrue);
    expect(parse('ㅎㅎ').openings, isEmpty);
  });
}
