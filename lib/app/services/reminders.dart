import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/timing/kst.dart';
import '../data/ticket.dart';

/// 알림이 제때 갈 수 있는지.
enum ReminderAccess {
  ready,

  /// 안드로이드가 배터리를 아끼느라 몇 분 늦게 보낼 수 있습니다.
  delayed,

  /// 기기에서 알림이 꺼져 있습니다.
  off,
}

/// 오픈 전 알림.
class Reminders {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// 알림을 눌러 열어야 할 티켓.
  final ValueNotifier<String?> opened = ValueNotifier(null);

  bool _ready = false;

  /// 알림을 눌러서 앱을 켰는지.
  bool launchedFromReminder = false;

  /// 웹과 데스크톱에서는 예약 알림을 쓰지 않습니다.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();

  Future<void> start() async {
    if (!isSupported) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          // 허락은 사용자가 알림을 켤 때 구합니다. 앱을 켜자마자 묻지 않습니다.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) => opened.value = r.payload,
      );
      _ready = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        launchedFromReminder = true;
        opened.value = launch!.notificationResponse?.payload;
      }
    } catch (error) {
      debugPrint('reminders: $error');
    }
  }

  /// 지금 알림이 제때 갈 수 있는지. 묻지는 않습니다.
  Future<ReminderAccess> check() => _ask(() async {
        final android = _android;
        if (android == null) {
          final given = await _ios?.checkPermissions();
          return _access(allowed: given?.isEnabled ?? false);
        }
        return _access(
          allowed: await android.areNotificationsEnabled() ?? true,
          exact: await android.canScheduleExactNotifications() ?? true,
        );
      });

  /// 알림을 보내도 되는지 묻습니다. 이미 답한 적이 있으면 창 없이 그 답을 돌려줍니다.
  Future<ReminderAccess> request() => _ask(() async {
        final android = _android;
        if (android == null) {
          return _access(
              allowed: await _ios?.requestPermissions(
                      alert: true, sound: true) ??
                  false);
        }
        return _access(
          allowed: await android.requestNotificationsPermission() ?? false,
          exact: await android.canScheduleExactNotifications() ?? true,
        );
      });

  /// 안드로이드의 "알람 및 리마인더" 설정으로 보내고, 돌아오면 다시 확인합니다.
  Future<ReminderAccess> requestExact() => _ask(() async {
        await _android?.requestExactAlarmsPermission();
        return check();
      });

  /// 기기의 알림 설정을 엽니다.
  Future<void> openSettings() async {
    try {
      await (_android?.openAppNotificationSettings() ??
          _ios?.openAppNotificationSettings());
    } catch (error) {
      debugPrint('reminders: $error');
    }
  }

  ReminderAccess _access({required bool allowed, bool exact = true}) =>
      !allowed
          ? ReminderAccess.off
          : exact
              ? ReminderAccess.ready
              : ReminderAccess.delayed;

  Future<ReminderAccess> _ask(Future<ReminderAccess> Function() ask) async {
    // 알림을 쓰지 않는 기기에서는 탈이 난 것이 아닙니다.
    if (!isSupported) return ReminderAccess.ready;
    if (!_ready) return ReminderAccess.off;
    try {
      return await ask();
    } catch (error) {
      debugPrint('reminders: $error');
      return ReminderAccess.off;
    }
  }

  Timer? _pending;
  int _turn = 0;

  /// 티켓이 바뀔 때마다 전부 지우고 다시 겁니다. 잇따라 바뀌면 한 번만 합니다.
  void sync(List<Ticket> tickets) {
    if (!_ready) return;
    _pending?.cancel();
    _pending = Timer(const Duration(milliseconds: 600), () => _sync(tickets));
  }

  /// 이미 떠 있는 알림 가운데 지웠거나 고친 티켓의 것을 치웁니다. 그대로 두면 없는
  /// 오픈까지 남은 시간을 계속 셉니다.
  Future<void> _sweep(List<Ticket> tickets, int nowUs) async {
    final fine = shownReminders(tickets, nowUs: nowUs);
    try {
      for (final shown in await _plugin.getActiveNotifications()) {
        final id = shown.id;
        if (id != null && !fine.contains(id)) await _plugin.cancel(id: id);
      }
    } catch (error) {
      // 못 치워도 새 알림은 걸어야 합니다.
      debugPrint('reminders: $error');
    }
  }

  Future<void> _sync(List<Ticket> tickets) async {
    // 거는 동안 티켓이 또 바뀌면 새로 시작한 쪽에 맡깁니다. 그대로 두면 지운 티켓의
    // 알림이 섞여 남습니다.
    final turn = ++_turn;
    try {
      await _plugin.cancelAllPendingNotifications();
      final now = DateTime.now().microsecondsSinceEpoch;
      await _sweep(tickets, now);
      final exact = await _android?.canScheduleExactNotifications() ?? true;
      for (final plan in planReminders(tickets, nowUs: now)) {
        if (turn != _turn) return;
        // 안드로이드 알림은 남은 시간을 직접 셉니다. 제목이 낡지 않도록 이름을 적습니다.
        final live = plan.counts && _android != null;
        await _plugin.zonedSchedule(
          id: plan.id,
          title: live ? plan.name : plan.title,
          body: live ? plan.liveBody : plan.body,
          payload: plan.ticketId,
          scheduledDate: tz.TZDateTime.fromMicrosecondsSinceEpoch(
              tz.UTC, plan.atUs),
          // 매일 열리는 티켓은 한 번만 걸어 두면 날마다 같은 시각에 울립니다.
          matchDateTimeComponents:
              plan.daily ? DateTimeComponents.time : null,
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              'open',
              '오픈 알림',
              channelDescription: '예매가 열리기 전에 미리 알려드려요',
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.reminder,
              when: live ? plan.openUs ~/ 1000 : null,
              usesChronometer: live,
              chronometerCountDown: live,
              timeoutAfter: (plan.untilUs - plan.atUs) ~/ 1000,
            ),
            iOS: const DarwinNotificationDetails(
              interruptionLevel: InterruptionLevel.active,
            ),
          ),
        );
      }
    } catch (error) {
      debugPrint('reminders: $error');
    }
  }
}

class ReminderPlan {
  const ReminderPlan({
    required this.ticketId,
    required this.name,
    required this.minutes,
    required this.openUs,
    required this.untilUs,
    this.daily = false,
  });

  final String ticketId;
  final String name;

  /// 오픈 몇 분 전인지.
  final int minutes;
  final int openUs;

  /// 날마다 같은 시각에 되풀이할지.
  final bool daily;

  /// 이때가 지나면 쓸모가 없어 저절로 치웁니다.
  final int untilUs;

  int get atUs => openUs - minutes * _minuteUs;

  /// 한 시간 안쪽이면 알림이 초 단위로 세어 줍니다. 되풀이되는 알림은 처음 걸 때의
  /// 시각을 그대로 들고 다니므로 세지 않습니다.
  bool get counts => minutes <= 60 && !daily;

  /// 티켓과 여는 시각이 같으면 언제 걸어도 같은 번호.
  int get id => reminderId(ticketId, minutes, daily ? 0 : openUs);

  String get _clock => spokenClock(instantOf(openUs));

  String get title => '${reminderLabel(minutes)} 뒤에 열려요';
  String get body => '$name · $_clock';
  String get liveBody => '$_clock에 열려요';
}

const _minuteUs = 60000000;
const _dayUs = 86400000000;

/// 걸어야 할 알림을 가까운 순서로 고릅니다. iOS는 앱마다 64개까지만 받습니다.
List<ReminderPlan> planReminders(List<Ticket> tickets, {required int nowUs}) {
  final plans = <ReminderPlan>[];
  for (final ticket in tickets) {
    if (!ticket.opening.remindable) continue;
    final open = ticket.opening.nextUs(nowUs);
    if (open == null) continue;
    final daily = ticket.opening.repeats;
    // 다음 알림이 오면 앞의 알림은 치웁니다. 마지막 것은 열린 뒤 1분까지 둡니다.
    var until = open + _minuteUs;
    for (final minutes in [...ticket.reminders]..sort()) {
      final at = open - minutes * _minuteUs;
      // 날마다 열리는데 하루 전에 알리면 오늘 열리는 순간에 울립니다.
      if (daily ? minutes * _minuteUs >= _dayUs : at <= nowUs) break;
      // 오늘 울릴 때가 지났으면 내일부터 울립니다.
      final late = at <= nowUs ? _dayUs : 0;
      plans.add(ReminderPlan(
        ticketId: ticket.id,
        name: ticket.displayTitle,
        minutes: minutes,
        openUs: open + late,
        untilUs: until + late,
        daily: daily,
      ));
      until = at;
    }
  }
  plans.sort((a, b) => a.atUs.compareTo(b.atUs));
  return plans.take(60).toList();
}

/// 알림의 번호. 앱을 다시 켜도 같아야 떠 있는 알림을 알아봅니다.
int reminderId(String ticketId, int minutes, int openUs) {
  var hash = 0x811C9DC5;
  for (final unit in '$ticketId/$minutes/$openUs'.codeUnits) {
    hash = (hash ^ unit) * 0x01000193 & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

/// 떠 있어도 되는 알림의 번호. 지웠거나, 끝냈거나, 시각을 고친 티켓의 것은 빠집니다.
Set<int> shownReminders(List<Ticket> tickets, {required int nowUs}) => {
      for (final ticket in tickets)
        if (ticket.opening.remindable)
          // 열린 뒤 1분까지는 그대로 둡니다.
          if (ticket.opening.nextUs(nowUs - _minuteUs) case final int open)
            for (final minutes in ticket.reminders)
              reminderId(
                  ticket.id, minutes, ticket.opening.repeats ? 0 : open),
    };

/// `10분`, `1시간`, `하루`.
String reminderLabel(int minutes) => switch (minutes) {
      1440 => '하루',
      >= 60 when minutes % 60 == 0 => '${minutes ~/ 60}시간',
      _ => '$minutes분',
    };
