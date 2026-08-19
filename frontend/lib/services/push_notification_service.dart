import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_service.dart';
import 'notification_service.dart';

/// Handles messages that arrive while the app is terminated or backgrounded.
///
/// Runs in its own isolate, so it must be a top-level function and must carry
/// `@pragma('vm:entry-point')` — without it the AOT compiler tree-shakes it out
/// of release builds and background pushes crash the isolate.
///
/// The server sends `notification` payloads, which Android and iOS render in
/// the tray themselves; there is nothing to draw here. The hook exists so
/// data-only messages (badge counts, silent sync) have somewhere to land.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[push] background message: ${message.messageId}');
}

/// Firebase Cloud Messaging: device-token registration and message handling.
///
/// Every entry point degrades to a silent no-op when Firebase is unavailable —
/// no `google-services.json` in the build, or an initialization failure — so
/// the app runs unchanged on a machine that has never touched the Firebase
/// console. Mirrors the backend, where [server/utils/push.js] is also a no-op
/// unless `FIREBASE_SERVICE_ACCOUNT` is set.
class PushNotificationService {
  static final PushNotificationService _instance =
      PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  final ApiService _api = ApiService();

  bool _available = false;
  bool _initialized = false;
  String? _currentToken;

  /// Whether Firebase initialized successfully. False means every push is a
  /// no-op; the rest of the app is unaffected.
  bool get isAvailable => _available;

  /// Initializes Firebase and wires up the message handlers.
  ///
  /// Safe to call unconditionally from `main()`: it never throws and never
  /// blocks startup on a network round-trip.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    // Push is Android/iOS only. firebase_messaging has a web implementation
    // but it needs a VAPID key and a service worker we do not ship.
    if (kIsWeb) return;

    try {
      await Firebase.initializeApp();
      _available = true;
    } catch (e) {
      // Missing google-services.json is the expected case here, not a bug.
      debugPrint('[push] Firebase unavailable, push disabled: $e');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    final messaging = FirebaseMessaging.instance;

    // iOS shows nothing while the app is in the foreground unless asked to.
    // On Android this call is a no-op.
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    try {
      await messaging.requestPermission();
    } catch (e) {
      debugPrint('[push] permission request failed: $e');
    }

    // Foreground messages never reach the system tray on Android, so redraw
    // them through flutter_local_notifications or the user sees nothing.
    FirebaseMessaging.onMessage.listen((message) {
      final notification = message.notification;
      if (notification == null) return;
      NotificationService().showPushMessage(
        title: notification.title ?? 'Looped',
        body: notification.body ?? '',
      );
    });

    // Tapping a tray notification that opened the app from background.
    // No deep links exist yet — the app just comes to the foreground.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('[push] opened from notification: ${message.messageId}');
    });

    // A refreshed token invalidates the one the server has on file. Re-register
    // straight away; the call is a no-op when nobody is logged in.
    messaging.onTokenRefresh.listen((token) {
      _currentToken = token;
      _sendToken(token);
    });
  }

  /// Registers this device's token with the backend. Call after every
  /// successful login and after auto-login, since the token is stored per user.
  Future<void> registerToken() async {
    if (!_available) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      _currentToken = token;
      await _sendToken(token);
    } catch (e) {
      debugPrint('[push] could not get FCM token: $e');
    }
  }

  /// Removes this device's token from the account server-side.
  ///
  /// Must run *before* the auth token is cleared on logout — the endpoint is
  /// authenticated. Without it the phone keeps receiving pushes for an account
  /// that is no longer signed in.
  Future<void> unregisterToken() async {
    if (!_available) return;
    final token = _currentToken ?? await _safeGetToken();
    if (token == null) return;
    try {
      await _api.delete('/auth/fcm-token', {'token': token});
    } catch (e) {
      debugPrint('[push] token un-registration failed: $e');
    }
    _currentToken = null;
  }

  Future<String?> _safeGetToken() async {
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  /// Fire-and-forget: a failed registration must never block the login flow.
  /// The next app start retries.
  Future<void> _sendToken(String token) async {
    try {
      await _api.put('/auth/fcm-token', {'token': token});
      debugPrint('[push] token registered');
    } catch (e) {
      debugPrint('[push] token registration failed: $e');
    }
  }
}
