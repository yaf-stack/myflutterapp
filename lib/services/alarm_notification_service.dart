import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:learning/models/todo.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class AlarmNotificationService {
  AlarmNotificationService._();

  static const String actionComplete = 'alarm_complete';
  static const String actionSnooze = 'alarm_snooze';
  static const String _permissionsPromptedKey = 'alarm_permissions_prompted';

  static final AlarmNotificationService instance = AlarmNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<NotificationResponse> _responseController =
      StreamController<NotificationResponse>.broadcast();

  bool _isInitialized = false;
  NotificationResponse? _launchResponse;

  Stream<NotificationResponse> get responses => _responseController.stream;

  NotificationResponse? consumeLaunchResponse() {
    final response = _launchResponse;
    _launchResponse = null;
    return response;
  }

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

    await _plugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (response) {
        _responseController.add(response);
      },
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final prefs = await SharedPreferences.getInstance();
    final permissionsPrompted = prefs.getBool(_permissionsPromptedKey) ?? false;
    if (!permissionsPrompted) {
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
      await androidPlugin?.requestFullScreenIntentPermission();
      await androidPlugin?.requestNotificationPolicyAccess();
      await prefs.setBool(_permissionsPromptedKey, true);
    }

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      _launchResponse = launchDetails?.notificationResponse;
    }

    _isInitialized = true;
  }

  NotificationDetails _notificationDetails() {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'alarm_tasks_channel_v2',
        'Alarm Tasks',
        channelDescription: 'Scheduled alarm notifications for todo tasks',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        playSound: true,
        enableVibration: true,
        fullScreenIntent: true,
        channelBypassDnd: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        vibrationPattern: Int64List.fromList([0, 1200, 200, 1200]),
        autoCancel: false,
        ongoing: true,
        onlyAlertOnce: false,
        visibility: NotificationVisibility.public,
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionComplete,
            'Complete',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            actionSnooze,
            'Snooze 10m',
            showsUserInterface: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      macOS: const DarwinNotificationDetails(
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

    final now = tz.TZDateTime.now(tz.local);
    final tz.TZDateTime scheduledDate = tz.TZDateTime.from(
      todo.dueDateTime,
      tz.local,
    );
    final tz.TZDateTime safeScheduledDate = scheduledDate.isAfter(now)
        ? scheduledDate
        : now.add(const Duration(seconds: 5));

    await _plugin.zonedSchedule(
      id: todo.notificationId,
      title: todo.title,
      body:
          '${todo.priorityLabel} priority - due at ${todo.dueDateTime.hour.toString().padLeft(2, '0')}:${todo.dueDateTime.minute.toString().padLeft(2, '0')}',
      scheduledDate: safeScheduledDate,
      notificationDetails: _notificationDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: jsonEncode(todo.toJson()),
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
