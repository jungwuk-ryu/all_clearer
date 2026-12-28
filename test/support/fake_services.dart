import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:allclearer/app/core/cue/cue_engine.dart';
import 'package:allclearer/app/core/cue/cue_plan.dart';
import 'package:allclearer/app/core/cue/outputs.dart';
import 'package:allclearer/app/core/time/boundary_sampler.dart';
import 'package:allclearer/app/core/time/clock_fix.dart';
import 'package:allclearer/app/core/time/clock_service.dart';
import 'package:allclearer/app/core/time/monotonic_clock.dart';
import 'package:allclearer/app/core/time/sync_backend.dart';
import 'package:allclearer/app/core/time/sync_types.dart';
import 'package:allclearer/app/core/time/time_source.dart';
import 'package:allclearer/app/core/timing/kst.dart';
import 'package:allclearer/app/data/settings.dart';
import 'package:allclearer/app/data/store.dart';
import 'package:allclearer/app/platform/inbox.dart';
import 'package:allclearer/app/platform/page_opener.dart';
import 'package:allclearer/app/platform/pip_output.dart';
import 'package:allclearer/app/services/ad_service.dart';
import 'package:allclearer/app/services/reminders.dart';
import 'package:allclearer/app/services/services.dart';
import 'package:allclearer/app/services/telemetry.dart';
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 와이파이나 셀룰러에 연결된 척합니다.
class FakeLink extends ConnectivityPlatform {
  FakeLink(this.type);

  ConnectivityResult type;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [type];
}

class FakeSound implements SoundOutput {
  List<TimedCue> cues = const [];
  int prepared = 0;
  int refreshed = 0;
  int cancelled = 0;

  @override
  Future<bool> prepare(SoundTheme theme) async {
    prepared++;
    return true;
  }

  @override
  void schedule(List<TimedCue> cues) => this.cues = cues;
  @override
  void refresh() => refreshed++;
  @override
  void cancel() {
    cancelled++;
    cues = const [];
  }

  @override
  void play(CueKind kind) {}
  @override
  Future<void> release() async {}
}

class FakeHaptics implements HapticOutput {
  List<TimedCue> cues = const [];
  @override
  bool get isAvailable => true;
  @override
  void schedule(List<TimedCue> cues) => this.cues = cues;
  @override
  void cancel() => cues = const [];
  @override
  void play(CueKind kind) {}
}

class FakeVoice implements VoiceOutput {
  final spoken = <String>[];
  @override
  void prepare() {}
  @override
  void speak(String text) => spoken.add(text);
  @override
  void stop() {}
}

class FakePip implements PipOutput {
  FakePip({this.isSupported = true, this.showsApp = false});

  @override
  final bool isSupported;
  @override
  final bool showsApp;
  @override
  final ValueNotifier<bool> active = ValueNotifier(false);

  PipScene? scene;
  Rect? source;
  bool auto = false;

  @override
  Future<void> prepare() async {}
  @override
  Future<bool> enter(PipScene scene) async {
    this.scene = scene;
    return active.value = true;
  }

  @override
  void update(PipScene scene) => this.scene = scene;
  @override
  void setSource(Rect rect) => source = rect;
  @override
  void setAutoEnter(bool enabled, PipScene? scene) => auto = enabled;
  @override
  Future<void> exit() async => active.value = false;
}

/// 앱 밖으로 나가는 대신 무엇을 열려 했는지 적어 둡니다.
class FakePages extends PageOpener {
  FakePages({this.canSplit = false});

  @override
  bool canSplit;

  final opened = <({Uri link, bool follow, bool beside})>[];

  /// 여는 순간의 화면을 들여다봅니다.
  void Function()? onOpen;

  /// 열 수 있는 앱이 있는지.
  bool works = true;

  @override
  Future<void> prepare() async {}

  @override
  Future<bool> open(Uri link, {bool follow = false, bool beside = false}) async {
    onOpen?.call();
    opened.add((link: link, follow: follow, beside: beside));
    return works;
  }
}

class FakeTelemetry extends Telemetry {
  final events = <String>[];
  @override
  Future<void> start() async {}
  @override
  void log(String name, [Map<String, Object>? parameters]) => events.add(name);
}

class FakeAds implements AdService {
  int shown = 0;
  @override
  Future<void> showAppOpen({required bool Function() stillOk}) async {
    if (stillOk()) shown++;
  }
}

class FakeReminders extends Reminders {
  /// 기기가 알림을 어떻게 다루는지.
  ReminderAccess access = ReminderAccess.ready;

  int asked = 0;
  int askedExact = 0;
  int openedSettings = 0;

  @override
  Future<void> start() async {}

  @override
  Future<ReminderAccess> check() async => access;

  @override
  Future<ReminderAccess> request() async {
    asked++;
    return access;
  }

  @override
  Future<ReminderAccess> requestExact() async {
    askedExact++;
    return access = ReminderAccess.ready;
  }

  @override
  Future<void> openSettings() async => openedSettings++;
}

/// 서버도 표준시도 [epochUs]만큼 앞서 있는 가짜 세상.
class FakeBackend implements SyncBackend {
  FakeBackend(this.clock, this._offsetUs);

  final MonotonicClock clock;
  final int _offsetUs;

  /// 단조 시계가 멈춰 있던 만큼 더 벌어진 차이.
  int extraUs = 0;

  /// 표준시 − 단조 시계.
  int get offsetUs => _offsetUs + extraUs;

  /// 서버 시계가 표준시와 어긋난 정도.
  int serverAheadUs = 1800;
  int rttUs = 24000;
  int jitterUs = 3200;
  int siteCalls = 0;
  SyncFailure? failure;

  /// 사이트를 재는 데 걸리는 시간. 마감이 먼저 오면 거기서 끝냅니다.
  Duration takes = Duration.zero;

  /// 이만큼 재고 나면 도중에 그만두어도 쓸 만한 결과가 남습니다. 비워 두면 끝까지 재야만
  /// 알려 줍니다.
  Duration? usableAfter;

  /// 인터넷이 되는지. 끊기면 표준시도 구하지 못합니다.
  bool online = true;

  /// 기기 시계가 표준시와 어긋난 정도. 조금 늦습니다.
  int deviceAheadUs = -128000;

  @override
  Future<StandardMeasurement?> measureStandard() async => !online
      ? null
      : StandardMeasurement(
          clock: ClockFix(
              offsetUs: offsetUs, errorUs: 2600, measuredAtUs: clock.nowUs()),
          via: StandardVia.ntp,
          servers: 4,
          agreed: 4,
        );

  @override
  Future<SiteMeasurement> measureSite(
    SiteSource site, {
    SamplingPlan plan = const SamplingPlan(),
    void Function(SyncProgress progress)? onProgress,
    Future<void>? enough,
  }) async {
    siteCalls++;
    var stopped = false;
    enough?.then((_) => stopped = true);
    final began = clock.nowUs();
    final end = math.min(
        began + takes.inMicroseconds, plan.deadlineUs ?? 1 << 60);
    while (!stopped && clock.nowUs() < end) {
      await Future<void>.delayed(Duration(
          microseconds: math.min(500000, end - clock.nowUs())));
      final spent = Duration(microseconds: clock.nowUs() - began);
      onProgress?.call(SyncProgress(
        requests: spent.inMilliseconds ~/ 500,
        errorUs: 61000,
        rttUs: rttUs,
        soFar: usableAfter == null || spent < usableAfter! ? null : _measured(),
      ));
    }
    if (!online) throw const SyncException(SyncFailure.offline);
    if (failure case final reason?) throw SyncException(reason);
    onProgress?.call(
        SyncProgress(requests: 3, errorUs: 61000, rttUs: rttUs));
    return _measured();
  }

  SiteMeasurement _measured() => SiteMeasurement(
        readings: [
          ServerReading(
              offsetUs: offsetUs + serverAheadUs,
              errorUs: 3400,
              maxErrorUs: 9800,
              requests: 9),
          ServerReading(
              offsetUs: offsetUs + serverAheadUs - 900,
              errorUs: 4100,
              maxErrorUs: 11200,
              requests: 5),
        ],
        measuredAtUs: clock.nowUs(),
        networkRttUs: rttUs,
        httpRttUs: rttUs + 18000,
        jitterUs: jitterUs,
        agreement: 1,
        steps: const [
          500000, 250000, 130000, 66000, 34000, 18000, 9800, 6100, 4200, 3400,
        ],
      );
}

class _Awake {
  bool on = false;
}

/// 기기가 잠들면 함께 멈추는 브라우저의 시계.
class NappingClock extends ManualClock {
  NappingClock(super.us);

  @override
  bool get survivesSleep => false;
}

/// 화면을 띄우는 데 필요한 모든 것을 갖춘 가짜 앱.
class FakeWorld {
  FakeWorld._(this.clock, this.backend, this.services, this._awake);

  final ManualClock clock;
  final FakeBackend backend;
  final AppServices services;

  /// 화면을 켜 두라고 했는지.
  bool get awake => _awake.on;
  final _Awake _awake;

  FakePip get pip => services.pip as FakePip;
  FakePages get pages => services.pages as FakePages;
  FakeReminders get reminders => services.reminders as FakeReminders;
  FakeSound get sound => services.cues.sound as FakeSound;
  FakeHaptics get haptics => services.cues.haptics as FakeHaptics;
  FakeVoice get voice => services.cues.voice as FakeVoice;
  AppStore get store => services.store;

  /// 가짜 세상의 지금(epoch µs).
  int get nowUs => clock.us + backend.offsetUs;

  static Future<FakeWorld> create({
    DateTime? now,
    PipOutput? pip,
    Settings settings = const Settings(onboarded: true),
    bool online = true,
    ManualClock? clock,
  }) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    SharedPreferences.setMockInitialValues({});
    clock ??= ManualClock(5000000000);
    final at = (now ?? kst(2027, 1, 5, 19, 42)).microsecondsSinceEpoch;
    final backend = FakeBackend(clock, at - clock.us)..online = online;
    final store = await AppStore.open();
    store.settings = settings;
    final clocks = ClockService(
      backend: backend,
      clock: clock,
      wallUs: () => clock!.us + backend.offsetUs + backend.deviceAheadUs,
    );
    await clocks.standard();
    final awake = _Awake();
    return FakeWorld._(
      clock,
      backend,
      AppServices(
        store: store,
        clocks: clocks,
        cues: CueEngine(
          sound: FakeSound(),
          haptics: FakeHaptics(),
          voice: FakeVoice(),
          clock: clock,
        ),
        pip: pip ?? FakePip(),
        pages: FakePages(),
        inbox: Inbox(),
        reminders: FakeReminders(),
        telemetry: FakeTelemetry(),
        ads: FakeAds(),
        keepAwake: (on) => awake.on = on,
      ),
      awake,
    );
  }
}
