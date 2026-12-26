import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/timing/kst.dart';
import '../data/ticket.dart';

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

  /// 알림을 보내도 되는지 묻습니다.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final android = _android;
      if (android != null) {
        final allowed = await android.requestNotificationsPermission() ?? false;
        if (allowed && !(await android.canScheduleExactNotifications() ?? true)) {
          await android.requestExactAlarmsPermission();
        }
        return allowed;
      }
      return await _plugin
              .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin>()
              ?.requestPermissions(alert: true, sound: true) ??
          false;
    } catch (error) {
      debugPrint('reminders: $error');
      return false;
    }
  }

  Timer? _pending;

  /// 티켓이 바뀔 때마다 전부 지우고 다시 겁니다. 잇따라 바뀌면 한 번만 합니다.
  void sync(List<Ticket> tickets) {
    if (!_ready) return;
    _pending?.cancel();
    _pending = Timer(const Duration(milliseconds: 600), () => _sync(tickets));
  }

  Future<void> _sync(List<Ticket> tickets) async {
    try {
      await _plugin.cancelAllPendingNotifications();
      final now = DateTime.now().microsecondsSinceEpoch;
      final exact = await _android?.canScheduleExactNotifications() ?? true;
      final plans = planReminders(tickets, nowUs: now);
      for (final (index, plan) in plans.indexed) {
        await _plugin.zonedSchedule(
          id: 1000 + index,
          title: plan.title,
          body: plan.body,
          payload: plan.ticketId,
          scheduledDate: tz.TZDateTime.fromMicrosecondsSinceEpoch(
              tz.UTC, plan.atUs),
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'open',
              '오픈 알림',
              channelDescription: '예매가 열리기 전에 미리 알려드려요',
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.reminder,
            ),
            iOS: DarwinNotificationDetails(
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
    required this.atUs,
    required this.title,
    required this.body,
  });

  final String ticketId;
  final int atUs;
  final String title;
  final String body;
}

/// 걸어야 할 알림을 가까운 순서로 고릅니다. iOS는 앱마다 64개까지만 받습니다.
List<ReminderPlan> planReminders(List<Ticket> tickets, {required int nowUs}) {
  final plans = <ReminderPlan>[];
  for (final ticket in tickets) {
    final open = ticket.opening.nextUs(nowUs);
    if (open == null) continue;
    for (final minutes in ticket.reminders) {
      final at = open - minutes * 60000000;
      if (at <= nowUs) continue;
      final when = spokenClock(instantOf(open));
      plans.add(ReminderPlan(
        ticketId: ticket.id,
        atUs: at,
        title: '${reminderLabel(minutes)} 뒤에 열려요',
        body: '${ticket.displayTitle} · $when',
      ));
    }
  }
  plans.sort((a, b) => a.atUs.compareTo(b.atUs));
  return plans.take(60).toList();
}

/// `10분`, `1시간`, `하루`.
String reminderLabel(int minutes) => switch (minutes) {
      1440 => '하루',
      >= 60 when minutes % 60 == 0 => '${minutes ~/ 60}시간',
      _ => '$minutes분',
    };
