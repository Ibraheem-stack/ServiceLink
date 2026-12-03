
import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<String>? _registeredSubscription;
  StreamSubscription<String>? _unregisteredSubscription;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;

  static final StreamController<Map<String, dynamic>> _tapController =
      StreamController<Map<String, dynamic>>.broadcast();

  static Stream<Map<String, dynamic>> get onNotificationTap =>
      _tapController.stream;

  bool _initialized = false;

  String? _currentInstallationId;
  String? _registeredUserId;

  static const String channelId = 'service_link_notifications';
  static const String channelName = 'ServiceLink Notifications';

  Future<void> initialize() async {
    if (_initialized) return;

    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );

    await _localNotifications.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: _onLocalNotificationTap,
    );

    const androidChannel = AndroidNotificationChannel(
      channelId,
      channelName,
      description: 'ServiceLink service and account updates',
      importance: Importance.max,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(androidChannel);

    // Listen for notifications received while the app is open.
    _foregroundSubscription =
        FirebaseMessaging.onMessage.listen(_showForegroundNotification);

    // Listen when the user taps a notification.
    _openedSubscription =
        FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);

    // Check whether the app was opened by tapping a notification.
    final initialMessage = await _messaging.getInitialMessage();

    if (initialMessage != null) {
      _handleMessageTap(initialMessage);
    }

    // Listen for Firebase Installation ID registration.
    // This listener must be active before register() is called.
    _registeredSubscription = _messaging.onRegistered.listen(
      (installationId) {
        _saveInstallationId(installationId);
      },
      onError: (error) {
        debugPrint('Firebase registration error: $error');
      },
    );

    // Listen when Firebase unregisters an installation.
    _unregisteredSubscription = _messaging.onUnregistered.listen(
      (installationId) {
        _deleteInstallationId(installationId);
      },
      onError: (error) {
        debugPrint('Firebase unregistration error: $error');
      },
    );

    // Register again when a user signs in.
    _authSubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn ||
          data.event == AuthChangeEvent.tokenRefreshed) {
        registerDeviceToken();
      }
    });

    _initialized = true;

    // Register the device if a user is already logged in.
    if (Supabase.instance.client.auth.currentUser != null) {
      await registerDeviceToken();
    }
  }

  Future<void> registerDeviceToken() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;

      if (user == null) {
        debugPrint('No logged-in user. Device registration skipped.');
        return;
      }

      final permission = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (permission.authorizationStatus ==
          AuthorizationStatus.denied) {
        debugPrint('Notification permission denied.');
        return;
      }

      // Uses the newer Firebase Installation ID API.
      await _messaging.register();

      debugPrint('Firebase device registration requested.');
    } catch (error) {
      debugPrint('Device registration error: $error');
    }
  }

  Future<void> _saveInstallationId(String installationId) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;

      if (user == null) {
        _currentInstallationId = installationId;
        debugPrint('Installation ID received, but no user is logged in.');
        return;
      }

      _currentInstallationId = installationId;
      _registeredUserId = user.id;

      await Supabase.instance.client.from('device_tokens').upsert({
        'user_id': user.id,
        'installation_id': installationId,
        'device_type': 'android',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'installation_id');

      debugPrint('Firebase Installation ID saved successfully.');
    } catch (error) {
      debugPrint('Saving Installation ID failed: $error');
    }
  }

  Future<void> _deleteInstallationId(String installationId) async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id ??
          _registeredUserId;

      if (userId == null) return;

      await Supabase.instance.client
          .from('device_tokens')
          .delete()
          .eq('user_id', userId)
          .eq('installation_id', installationId);

      if (_currentInstallationId == installationId) {
        _currentInstallationId = null;
        _registeredUserId = null;
      }

      debugPrint('Firebase Installation ID removed.');
    } catch (error) {
      debugPrint('Removing Installation ID failed: $error');
    }
  }

  Future<void> unregisterCurrentDevice() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;

      if (user == null) return;

      final installationId = _currentInstallationId;

      // Remove the database record before signing out.
      if (installationId != null) {
        await Supabase.instance.client
            .from('device_tokens')
            .delete()
            .eq('user_id', user.id)
            .eq('installation_id', installationId);
      }

      _registeredUserId = user.id;
      _currentInstallationId = null;

      // Unregister this Firebase installation.
      await _messaging.unregister();

      debugPrint('This device has been unregistered.');
    } catch (error) {
      debugPrint('Device unregistration error: $error');
    }
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'ServiceLink';

    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        'You have a new notification.';

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: 'ServiceLink service and account updates',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: details,
      payload: jsonEncode(message.data),
    );
  }

  void _handleMessageTap(RemoteMessage message) {
    _tapController.add(message.data);
    debugPrint('Notification tapped: ${message.data}');
  }

  void _onLocalNotificationTap(NotificationResponse response) {
    final payload = response.payload;

    if (payload == null || payload.isEmpty) return;

    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      _tapController.add(data);
      debugPrint('Local notification tapped: $data');
    } catch (error) {
      debugPrint('Notification payload error: $error');
    }
  }

  Future<void> dispose() async {
    await _authSubscription?.cancel();
    await _registeredSubscription?.cancel();
    await _unregisteredSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
  }
}
