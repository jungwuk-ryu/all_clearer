import 'dart:convert';

import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/golden_timing.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/core/timing/opening.dart';
import 'package:allclearer/app/data/settings.dart';
import 'package:allclearer/app/data/sites.dart';
import 'package:allclearer/app/data/store.dart';
import 'package:allclearer/app/data/ticket.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    SharedPreferences.setMockInitialValues({});
  });

  test('저장한 것을 다시 열어도 그대로다', () async {
    final store = await AppStore.open();
    final ticket = Ticket(
      id: 't1',
      title: '별빛밴드 콘서트',
      source: const SiteSource('ticket.melon.com'),
      opening: OnceOpening.at(kst(2027, 1, 8, 20)),
      style: OpenStyle.strict,
      url: 'https://ticket.melon.com/x',
      reminders: const {30, 5},
      nudgeUs: -20000,
      basis: ClockBasis.server,
      done: const {'팝업 차단 풀기'},
      captcha: true,
    );
    store
      ..saveTicket(ticket)
      ..touchSite(const SiteSource('ticket.yes24.com'))
      ..touchSite(const SiteSource('ticket.melon.com'))
      ..saveStub(const Stub(
          id: 's1',
          title: '지난 공연',
          place: 'NOL 티켓',
          openedAtUs: 5,
          result: StubResult.success,
          memo: 'A구역 3열'))
      ..addDrill(const DrillRecord(drill: Drill.timing, atUs: 1, valueUs: 21000))
      ..settings = store.settings
          .copyWith(
              theme: ThemeChoice.dark,
              soundTheme: SoundTheme.bell,
              rehearseCaptcha: true);
    await pumpEventQueue();

    final again = await AppStore.open();
    expect(jsonEncode(again.tickets), jsonEncode([ticket]));
    expect(again.tickets.single.checklist, hasLength(5));
    expect(again.tickets.single.checklist.last, contains('보안문자'));
    expect(again.tickets.single.doneCount, 1);
    expect(again.recentSites.map((s) => s.host),
        ['ticket.melon.com', 'ticket.yes24.com']);
    expect(again.stubs.single.memo, 'A구역 3열');
    expect(again.drills.single.valueUs, 21000);
    expect(again.settings.theme, ThemeChoice.dark);
    expect(again.settings.soundTheme, SoundTheme.bell);
  });

  test('1.x의 프리셋·최근 사이트·설정을 이어받는다', () async {
    String preset(String name, Map<String, dynamic> sync, int? m, int? s) =>
        jsonEncode({
          'name': name,
          'time_sync': jsonEncode(sync),
          'time': jsonEncode({'minute': m, 'second': s}),
        });
    SharedPreferences.setMockInitialValues({
      'all_clear_preset_list': ['', '정각 멜론', '인터파크', '매분', '반시간'],
      'all_clear_preset_':
          preset('', {'id': 'device_time_sync'}, null, null),
      'all_clear_preset_정각 멜론': preset('정각 멜론',
          {'uri': 'https://ticket.melon.com', 'id': 'server_time_sync'}, null, null),
      'all_clear_preset_인터파크': preset('인터파크',
          {'uri': 'https://ticket.interpark.com', 'id': 'server_time_sync'}, 59, 57),
      'all_clear_preset_매분': preset('매분',
          {'server': 'time.kriss.re.kr', 'id': 'ntp_time_sync'}, null, 30),
      'all_clear_preset_반시간':
          preset('반시간', {'id': 'device_time_sync'}, 30, 5),
      'setting_fast_forward_정각 멜론': '150',
      'setting_beep_반시간': 'false',
      'setting_heartbeat_반시간': 'true',
      'setting_screen_lighting_반시간': 'false',
      'server_url_input_recent_uri_list': [
        'ticket.interpark.com',
        'ticket.yes24.com',
        'tickets.interpark.com',
        'sugang.snu.ac.kr:8443',
      ],
    });

    final store = await AppStore.open();
    expect(store.tickets.map((t) => t.title),
        ['정각 멜론', '인터파크', '매분', '반시간']);
    expect(store.tickets.map((t) => t.source.key),
        ['site:ticket.melon.com', 'site:nol.yanolja.com', 'standard', 'device']);
    expect(store.tickets.map((t) => t.opening), const [
      RepeatOpening.onTheHour,
      RepeatOpening(RepeatUnit.hour, 59 * 60 + 57),
      RepeatOpening(RepeatUnit.minute, 30),
      RepeatOpening(RepeatUnit.hour, 1805),
    ]);
    expect(store.tickets.first.nudgeUs, -150000);
    expect(store.tickets.first.category, TicketCategory.show);
    expect(store.recentSites.map((s) => s.authority),
        ['sugang.snu.ac.kr:8443', 'nol.yanolja.com', 'ticket.yes24.com']);
    expect(store.settings.sound, isFalse);
    expect(store.settings.flash, isFalse);
    expect(store.settings.haptics, isTrue);

    // 한 번만 옮기고, 지운 것이 되살아나지 않아야 합니다.
    store.removeTicket(store.tickets.first.id);
    await pumpEventQueue();
    expect((await AppStore.open()).tickets, hasLength(3));
  });

  test('저장값이 망가져도 앱은 시작한다', () async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString('v2.tickets', '{{{');
    await prefs.setString('v2.stubs', '[{"id":1},3,null]');
    await prefs.setString('v2.settings', '[]');
    final store = await AppStore.open();
    expect(store.tickets, isEmpty);
    expect(store.stubs, isEmpty);
    expect(store.settings.sound, isTrue);
  });
}
