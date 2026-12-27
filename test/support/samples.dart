import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/golden_timing.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/core/timing/tap_profile.dart';
import 'package:allclearer/app/data/sites.dart';
import 'package:allclearer/app/data/ticket.dart';

import 'fake_services.dart';

Ticket concertTicket(int atUs,
        {String id = 't1', String title = '별빛밴드 겨울 콘서트'}) =>
    Ticket(
      id: id,
      title: title,
      source: const SiteSource('ticket.melon.com'),
      opening: OnceOpening(atUs),
      style: OpenStyle.button,
      done: const {'로그인과 본인인증 끝내기', '결제 수단 미리 등록하기'},
    );

/// 화면을 채울 만한 예시 자료.
void fillWorld(FakeWorld world) {
  final store = world.store;
  store
    ..saveTicket(concertTicket(kst(2027, 1, 5, 20).epochUs))
    ..saveTicket(Ticket(
      id: 't2',
      title: '프로농구 챔프전 1차전',
      source: const SiteSource('www.ticketlink.co.kr'),
      opening: OnceOpening.at(kst(2027, 1, 6, 11)),
      category: TicketCategory.sports,
    ))
    ..saveTicket(Ticket(
      id: 't3',
      title: '1학기 수강신청',
      source: const SiteSource('sugang.snu.ac.kr'),
      opening: OnceOpening.at(kst(2027, 1, 21, 8, 30)),
      category: TicketCategory.school,
    ));
  fillPractice(world);
  fillBook(world);
}

void fillPractice(FakeWorld world) {
  final at = world.nowUs;
  world.store.addTaps(TapProfile(
      downBiasUs: -31000,
      upBiasUs: 46000,
      sigmaUs: 19000,
      samples: 24,
      updatedAtUs: at));
  for (final sigma in [38, 34, 36, 27, 29, 24, 22, 19]) {
    world.store.addDrill(DrillRecord(
        drill: Drill.timing, atUs: at, valueUs: sigma * 1000));
  }
  world.store
    ..addDrill(DrillRecord(drill: Drill.captcha, atUs: at, valueUs: 3400000))
    ..addDrill(DrillRecord(drill: Drill.seat, atUs: at, valueUs: 1900000))
    ..addDrill(
        DrillRecord(drill: Drill.rehearsal, atUs: at, valueUs: 11300000));
}

void fillBook(FakeWorld world) {
  Stub stub(String id, String title, String place, DateTime at, bool success,
          int color) =>
      Stub(
        id: id,
        title: title,
        place: place,
        openedAtUs: at.epochUs,
        result: success ? StubResult.success : StubResult.miss,
        color: color,
      );
  world.store
    ..saveStub(stub('s1', '새벽라디오 단독 공연', 'NOL 티켓', kst(2026, 12, 2, 20), true,
        0xFF4B5CF0))
    ..saveStub(stub('s2', '뮤지컬 〈겨울 정원〉', 'YES24 티켓', kst(2026, 11, 18, 14),
        true, 0xFF1E7BFF))
    ..saveStub(stub('s3', '별빛밴드 팬미팅', '멜론티켓', kst(2026, 10, 9, 20), false,
        0xFF12B84A))
    ..saveStub(stub('s4', '한강 불꽃 요트', '카카오톡 예약하기', kst(2026, 9, 21, 10), true,
        0xFFFFC400))
    ..saveStub(stub('s5', '가을 야구 와일드카드', '티켓링크', kst(2026, 9, 30, 11), true,
        0xFFF23B3B));
}
