import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  /// flutter_local_notifications has no web implementation; every entry point
  /// no-ops on web so the app can run in a browser (design/dev preview).
  static bool get _unsupported => kIsWeb;

  Future<void> init() async {
    if (_unsupported || _initialized) return;

    tz_data.initializeTimeZones();
    
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    
    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await _notifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (details) {
        // Handle notification click if needed
      },
    );

    // Android 13+ requires the POST_NOTIFICATIONS runtime permission, otherwise
    // scheduled reminders are silently never shown to the user.
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.requestNotificationsPermission();

    // The channel FCM pushes land on. It has to exist before the first push
    // arrives: Android creates a low-importance fallback channel otherwise, and
    // importance can never be raised afterwards — the user would have to change
    // it by hand in system settings. Its id is declared to FCM in
    // AndroidManifest.xml (default_notification_channel_id).
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _pushChannelId,
        'Looped',
        description: 'Event reminders, friend requests and results',
        importance: Importance.high,
      ),
    );

    _initialized = true;
  }

  static const String _pushChannelId = 'looped_push';

  /// Draws a notification for an FCM message received while the app is in the
  /// foreground. Android suppresses the system tray in that state, so without
  /// this the user sees nothing at all.
  Future<void> showPushMessage({
    required String title,
    required String body,
  }) async {
    if (_unsupported) return;

    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      _pushChannelId,
      'Looped',
      channelDescription: 'Event reminders, friend requests and results',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFF00D9A5),
    );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    // Unique-ish id so a burst of pushes stacks instead of overwriting itself.
    final id = DateTime.now().millisecondsSinceEpoch.remainder(1 << 30);
    await _notifications.show(id, title, body, platformDetails);
  }

  Future<void> showHydrationReminder() async {
    if (_unsupported) return;
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'hydration_channel',
      'Hydration Reminders',
      channelDescription: 'Reminders to stay hydrated during dance sessions',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFF00D9A5), // Looped Accent
    );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _notifications.show(
      0,
      'Stay Hydrated! 💧',
      'Take a moment to drink some water and keep the energy up!',
      platformDetails,
    );
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    if (_unsupported) return;
    if (scheduledDate.isBefore(DateTime.now())) return;

    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'event_reminders',
      'Event Reminders',
      channelDescription: 'Reminders for events you are interested in',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFF00D9A5),
    );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    // One-shot reminder. Do NOT pass matchDateTimeComponents here:
    // DateTimeComponents.time would turn it into a DAILY repeating alarm.
    //
    // Use INEXACT scheduling: exactAllowWhileIdle needs the SCHEDULE_EXACT_ALARM
    // permission, which on Android 12+ is not granted by default and would make
    // zonedSchedule throw (so nothing gets scheduled at all). A few minutes of
    // slack is fine for an "event is starting" reminder, and inexact alarms need
    // no special permission.
    await _notifications.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledDate, tz.local),
      platformDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> cancelNotification(int id) async {
    if (_unsupported) return;
    await _notifications.cancel(id);
  }

  /// Returns all currently scheduled (pending) notifications.
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    if (_unsupported) return [];
    return _notifications.pendingNotificationRequests();
  }
}
