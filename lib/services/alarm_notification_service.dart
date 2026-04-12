import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:learning/models/todo.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class AlarmNotificationService {
  AlarmNotificationService._();

  static final AlarmNotificationService instance = AlarmNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }

    tz.initializeTimeZones();
    final timezoneInfo = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));

    const AndroidInitializationSettings androidInitializationSettings =
        AndroidInitializationSettings('ic_launcher');
    const DarwinInitializationSettings darwinInitializationSettings =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: androidInitializationSettings,
      iOS: darwinInitializationSettings,
      macOS: darwinInitializationSettings,
    );

    await _plugin.initialize(settings: initializationSettings);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();

    _isInitialized = true;
  }

  NotificationDetails _notificationDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        'alarm_tasks_channel',
        'Alarm Tasks',
        channelDescription: 'Scheduled alarm notifications for todo tasks',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        playSound: true,
        enableVibration: true,
        fullScreenIntent: true,
        visibility: NotificationVisibility.public,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      macOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  Future<void> scheduleTodo(Todo todo) async {
    if (todo.isCompleted) {
      await cancelTodo(todo);
      return;
    }

    final tz.TZDateTime scheduledDate = tz.TZDateTime.from(
      todo.dueDateTime,
      tz.local,
    );

    await _plugin.zonedSchedule(
      id: todo.notificationId,
      title: todo.title,
      body:
          '${todo.priorityLabel} priority - due at ${todo.dueDateTime.hour.toString().padLeft(2, '0')}:${todo.dueDateTime.minute.toString().padLeft(2, '0')}',
      scheduledDate: scheduledDate,
      notificationDetails: _notificationDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: jsonEncode(<String, dynamic>{
        'todoId': todo.id,
        'notificationId': todo.notificationId,
      }),
    );
  }

  Future<void> cancelTodo(Todo todo) async {
    await _plugin.cancel(id: todo.notificationId);
  }

  Future<void> rescheduleAll(List<Todo> todos) async {
    for (final todo in todos) {
      if (todo.isCompleted) {
        await cancelTodo(todo);
      } else {
        await scheduleTodo(todo);
      }
    }
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}
