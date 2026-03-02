import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class NotificationService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String channelId = 'chat_messages';
  static const String channelName = 'Chat Messages';

  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  // Store the current token locally to avoid redundant writes
  String? _currentToken;

  // Initialize notifications
  Future<void> init(GlobalKey<NavigatorState> navigatorKey) async {
    if (kIsWeb) {
      return; // FCM initialization on Web differs and needs service worker config
    }

    // 1. Request Permission
    NotificationSettings settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      // 2. Initial token check and start listeners
      _setupTokenListeners(navigatorKey);

      // Original token check (still useful for immediate init if already logged in)
      String? token = await _fcm.getToken();
      if (token != null) {
        _currentToken = token;
        _saveTokenToFirestore(token);
      }

      // 3. Setup Local Notifications
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const InitializationSettings initializationSettings =
          InitializationSettings(android: initializationSettingsAndroid);
      await _localNotifications.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: (details) {
          if (details.payload != null) {
            _handleMessage({'senderId': details.payload!}, navigatorKey);
          }
        },
      );

      // 5. Handle Foreground Messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        _showLocalNotification(message);
      });

      // 6. Handle App Opened from Notification (when backgrounded)
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        if (message.data['senderId'] != null) {
          _handleMessage(message.data, navigatorKey);
        }
      });

      RemoteMessage? initialMessage = await _fcm.getInitialMessage();
      if (initialMessage != null && initialMessage.data['senderId'] != null) {
        _handleMessage(initialMessage.data, navigatorKey);
      }
    }
  }

  // Save FCM token to Firestore
  Future<void> _saveTokenToFirestore(String token) async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      debugPrint("Saving FCM Token for user ${user.uid}");
      await _db.collection('users').doc(user.uid).set({
        'fcmToken': token,
      }, SetOptions(merge: true));
    }
  }

  void _setupTokenListeners(GlobalKey<NavigatorState> navigatorKey) {
    // Listen for token refreshes
    _fcm.onTokenRefresh.listen((newToken) {
      _currentToken = newToken;
      _saveTokenToFirestore(newToken);
    });

    // Listen for auth state changes to save token when user logs in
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

  // Show local notification for foreground messages
  Future<void> _showLocalNotification(RemoteMessage message) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Notifications for new chat messages',
      importance: Importance.max,
      priority: Priority.high,
    );
    const NotificationDetails platformChannelSpecifics =
        NotificationDetails(android: androidPlatformChannelSpecifics);

    await _localNotifications.show(
      message.hashCode,
      message.notification?.title ?? 'New Message',
      message.notification?.body ?? '',
      platformChannelSpecifics,
      payload: message.data['senderId'],
    );
  }

  // Logic to navigate to a specific chat (Deep Linking)
  void _handleMessage(
      Map<String, dynamic> data, GlobalKey<NavigatorState> navigatorKey) async {
    final String? senderId = data['senderId'];
    String? senderName = data['senderName'];

    if (senderId == null) return;

    // If name is missing, try to fetch it from Firestore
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

    // Wait for the navigator to be ready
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

// Background handler must be top-level
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Wait for Firebase to initialize before handling the message
  await Firebase.initializeApp();

  // Handle data-only messages manually if needed
  if (message.notification == null) {
    // You could show a local notification here if it's a data-only message
    debugPrint("Handling background data message: ${message.data}");
  }
}
