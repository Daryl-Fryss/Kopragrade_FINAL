import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local device notifications for KopraGrade.
///
/// The app does not use a remote push service. A notification is created on the
/// device when something finishes while the user is in the app, so a farmer or
/// buyer who switches away still sees that grading completed. That needs no
/// Firebase project, no server key and no Google account, and it works on
/// Android, iOS and the web (the browser asks for permission).
///
/// Everything here is best-effort: if the device denies notifications, the
/// platform is unsupported, or a test environment has no plugin, the app keeps
/// working and the in-app message is still shown.
class DeviceNotifications {
  DeviceNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _permissionGranted = false;

  /// Prepares the plugin. Safe to call more than once.
  ///
  /// On the web the permission prompt may only appear after a user action, so
  /// [requestPermission] is false there unless the user presses the button on
  /// the profile screen.
  static Future<bool> initialize({bool requestPermission = false}) async {
    try {
      if (!_initialized) {
        const settings = InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          web: WebInitializationSettings(),
        );
        await _plugin.initialize(settings: settings);
        _initialized = true;
      }
      if (requestPermission) {
        _permissionGranted = await _requestPermission();
      }
      return _permissionGranted;
    } catch (error) {
      // A missing plugin (widget tests), an unsupported browser or a denied
      // permission must never stop the app from starting.
      debugPrint('Device notifications are unavailable: $error');
      return false;
    }
  }

  /// Shows the system permission prompt where the platform allows it.
  ///
  /// Call this from a button on the web; browsers ignore prompts that are not
  /// tied to a user gesture.
  static Future<bool> requestPermission() async {
    if (!_initialized) {
      await initialize();
    }
    try {
      _permissionGranted = await _requestPermission();
    } catch (error) {
      debugPrint('Could not request notification permission: $error');
      _permissionGranted = false;
    }
    return _permissionGranted;
  }

  static Future<bool> _requestPermission() async {
    if (kIsWeb) {
      final web = _plugin.resolvePlatformSpecificImplementation<
          WebFlutterLocalNotificationsPlugin>();
      if (web == null) return false;
      if (web.permissionStatus == WebNotificationPermission.granted) {
        return true;
      }
      return await web.requestNotificationsPermission() ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>()
              ?.requestNotificationsPermission() ??
          false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin>()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    // macOS, Windows and Linux do not need a runtime prompt for this use.
    return true;
  }

  /// Notifies the user that one photo has been graded.
  static Future<void> showGradingResult({
    required String grade,
    required double confidence,
    required bool needsReview,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    if (kIsWeb) {
      final web = _plugin.resolvePlatformSpecificImplementation<
          WebFlutterLocalNotificationsPlugin>();
      if (web == null ||
          web.permissionStatus != WebNotificationPermission.granted) {
        return; // the browser only allows a prompt after a user action
      }
    }
    try {
      final score = confidence.toStringAsFixed(1);
      final body = needsReview
          ? '$grade at $score% confidence. Please review this result.'
          : '$grade at $score% confidence. Open KopraGrade to see the details.';
      await _show(title: 'Grading complete', body: body, payload: 'grading');
    } catch (error) {
      debugPrint('Could not show the grading notification: $error');
    }
  }

  /// Confirms that the account was created, even if the user leaves the app.
  static Future<void> showWelcome() async {
    if (!_initialized) {
      await initialize();
    }
    try {
      await _show(
        title: 'Welcome to KopraGrade',
        body:
            'Your account is ready. Upload or scan a copra photo to get your first grade.',
      );
    } catch (error) {
      debugPrint('Could not show the welcome notification: $error');
    }
  }

  /// A visible check for the defense demo ("Enable notifications" button).
  static Future<bool> showTestNotification() async {
    final allowed = await requestPermission();
    if (!allowed) return false;
    try {
      await _show(
        title: 'KopraGrade notifications are on',
        body: 'You will be notified here when a copra photo finishes grading.',
      );
      return true;
    } catch (error) {
      debugPrint('Could not show the test notification: $error');
      return false;
    }
  }

  static Future<void> _show({
    required String title,
    required String body,
    String? payload,
  }) {
    return _plugin.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'grading_results',
          'Grading results',
          channelDescription:
              'Shown when a copra photo finishes grading on this device',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
        web: WebNotificationDetails(requireInteraction: false),
      ),
      payload: payload,
    );
  }
}
