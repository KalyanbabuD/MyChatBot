import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

class NotificationService {
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
  FlutterLocalNotificationsPlugin();

  static const String channelId = 'chat_messages';
  static const String channelName = 'Chat Messages';

  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  String? _currentToken;

  /// Initialize notification service
  Future<void> init(GlobalKey<NavigatorState> navigatorKey) async {
    if (kIsWeb) return;

    /// Request notification permission
    NotificationSettings settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      debugPrint("Notification permission denied");
      return;
    }

    /// Setup token listeners
    _setupTokenListeners();

    /// Get initial token
    String? token = await _fcm.getToken();

    if (token != null) {
      _currentToken = token;
      await _saveTokenToFirestore(token);
    }

    /// Initialize local notifications
    const AndroidInitializationSettings androidInit =
    AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings =
    InitializationSettings(android: androidInit);

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        if (details.payload != null) {
          _handleMessage(
            {'senderId': details.payload!},
            navigatorKey,
          );
        }
      },
    );

    /// Foreground message
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      _showLocalNotification(message);
    });

    /// When app opened from notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      if (message.data['senderId'] != null) {
        _handleMessage(message.data, navigatorKey);
      }
    });

    /// When app launched from terminated state
    RemoteMessage? initialMessage = await _fcm.getInitialMessage();

    if (initialMessage != null && initialMessage.data['senderId'] != null) {
      _handleMessage(initialMessage.data, navigatorKey);
    }
  }

  /// Save FCM token in Firestore
  Future<void> _saveTokenToFirestore(String token) async {
    User? user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      await _db.collection('users').doc(user.uid).set({
        'fcmToken': token,
      }, SetOptions(merge: true));

      debugPrint("FCM token saved for user ${user.uid}");
    }
  }

  /// Listen for token refresh and login events
  void _setupTokenListeners() {
    /// Token refresh
    _fcm.onTokenRefresh.listen((newToken) {
      _currentToken = newToken;
      _saveTokenToFirestore(newToken);
    });

    /// User login listener
    FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (user != null) {
        String? token = _currentToken ?? await _fcm.getToken();

        if (token != null) {
          _currentToken = token;
          _saveTokenToFirestore(token);
        }
      }
    });
  }

  /// Show local notification when app is in foreground
  Future<void> _showLocalNotification(RemoteMessage message) async {
    const AndroidNotificationDetails androidDetails =
    AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Notifications for new chat messages',
      importance: Importance.max,
      priority: Priority.high,
    );

    const NotificationDetails details =
    NotificationDetails(android: androidDetails);

    await _localNotifications.show(
      message.hashCode,
      message.notification?.title ?? "New Message",
      message.notification?.body ?? "",
      details,
      payload: message.data['senderId'],
    );
  }

  /// Navigate to chat screen
  void _handleMessage(
      Map<String, dynamic> data,
      GlobalKey<NavigatorState> navigatorKey,
      ) async {
    final String? senderId = data['senderId'];
    String? senderName = data['senderName'];

    if (senderId == null) return;

    /// Fetch sender name if not available
    if (senderName == null || senderName.isEmpty) {
      try {
        final doc = await _db.collection('users').doc(senderId).get();

        if (doc.exists) {
          senderName = doc.data()?['displayName'];
        }
      } catch (e) {
        debugPrint("Error fetching sender name: $e");
      }
    }

    /// Wait for navigator
    int attempts = 0;

    while (navigatorKey.currentState == null && attempts < 10) {
      await Future.delayed(const Duration(milliseconds: 500));
      attempts++;
    }

    navigatorKey.currentState?.pushNamed(
      '/chat',
      arguments: {
        'senderId': senderId,
        'senderName': senderName ?? 'Chat',
      },
    );
  }
}

/// Background message handler
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  debugPrint("Background message received: ${message.data}");
}