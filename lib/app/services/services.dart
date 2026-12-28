import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/cue/cue_engine.dart';
import '../core/time/clock_service.dart';
import '../core/time/monotonic_clock.dart';
import '../core/timing/golden_timing.dart';
import '../core/timing/event_clock.dart';
import '../data/store.dart';
import '../data/ticket.dart';
import '../platform/haptic_output.dart';
import '../platform/inbox.dart';
import '../platform/page_opener.dart';
import '../platform/pip_output.dart';
import '../platform/soloud_sound.dart';
import '../platform/voice_output.dart';
import 'ad_service.dart';
import 'reminders.dart';
import 'spotlight.dart';
import 'telemetry.dart';

/// 화면이 쓰는 모든 것.
class AppServices {
  AppServices({
    required this.store,
    required this.clocks,
    required this.cues,
    required this.pip,
    required this.pages,
    required this.inbox,
    required this.reminders,
    required this.telemetry,
    required this.ads,
    this.keepAwake = _wakelock,
  }) : pointers = EventClock(clocks.clock);

  static Future<AppServices> create() async => AppServices(
        store: await AppStore.open(),
        clocks: ClockService(),
        cues: CueEngine(
          sound: SoloudSound(),
          haptics: createHapticOutput(),
          voice: createVoiceOutput(),
          lead: kIsWeb ? CueEngine.webLead : const Duration(seconds: 12),
        ),
        pip: createPipOutput(),
        pages: PageOpener(),
        inbox: Inbox(),
        reminders: Reminders(),
        telemetry: Telemetry(),
        ads: AdService(),
      );

  final AppStore store;
  final ClockService clocks;
  final CueEngine cues;
  final PipOutput pip;
  final PageOpener pages;
  final Inbox inbox;
  final Reminders reminders;
  final Telemetry telemetry;
  final AdService ads;

  /// 지금 신호와 작은 창을 쓰는 화면.
  final Spotlight spotlight = Spotlight();

  /// 터치가 일어난 순간을 읽습니다.
  final EventClock pointers;

  /// 화면이 꺼지지 않게 합니다.
  final void Function(bool on) keepAwake;

  MonotonicClock get clock => clocks.clock;

  static void _wakelock(bool on) =>
      unawaited(WakelockPlus.toggle(enable: on).catchError((Object _) {}));

  /// 티켓과 지금 상황에 맞춘 골든 타이밍.
  GoldenTiming goldenFor(Ticket ticket) {
    final settings = store.settings;
    if (!settings.golden) return GoldenTiming.plain(nudgeUs: ticket.nudgeUs);
    final result = clocks.stateOf(ticket.source).resultFor(ticket.basis);
    return GoldenTiming.compute(
      style: ticket.style,
      oneWayUs: result?.oneWayUs ?? 15000,
      jitterUs: result?.jitterUs ?? 8000,
      clockErrorUs: result?.clock.errorAt(clock.nowUs()) ?? 20000,
      profile: store.tapProfile,
      nudgeUs: ticket.nudgeUs,
    );
  }

  /// 표준시 기준의 지금(epoch µs). 아직 재지 못했으면 기기 시계입니다.
  int nowUs() => clocks.standardNowUs();
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      services != oldWidget.services;
}
