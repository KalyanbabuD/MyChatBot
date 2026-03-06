import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class LocationService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  StreamSubscription<Position>? _positionSubscription;

  static const String _mapsApiKey = 'AIzaSyDV62Sbhhqy2IhPxISiA54wFPh9oCcI3pw';

  // --- Permission Helpers ---

  Future<bool> checkAndRequestPermission() async {
    debugPrint('[LOC] Checking location permission...');
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('[LOC] ❌ Location service NOT enabled');
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    debugPrint('[LOC] Current permission: $permission');
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      debugPrint('[LOC] After requesting: $permission');
      if (permission == LocationPermission.denied) return false;
    }
    if (permission == LocationPermission.deniedForever) {
      debugPrint('[LOC] ❌ Permission denied forever');
      return false;
    }

    debugPrint('[LOC] ✅ Permission granted');
    return true;
  }

  Future<Position?> getCurrentPosition() async {
    final hasPermission = await checkAndRequestPermission();
    if (!hasPermission) return null;

    final pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    debugPrint('[LOC] 📍 Current position: ${pos.latitude}, ${pos.longitude}');
    return pos;
  }

  // --- Location Request Flow ---

  /// Send a location sharing request to another user
  Future<String> sendLocationRequest(String targetUserId) async {
    final currentUser = _auth.currentUser!;
    debugPrint(
        '[LOC] 📤 Sending location request from ${currentUser.uid} to $targetUserId');

    // Check for existing active session
    final existing = await _db
        .collection('location_sessions')
        .where('requesterId', isEqualTo: currentUser.uid)
        .where('targetId', isEqualTo: targetUserId)
        .where('status', whereIn: ['pending', 'active'])
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      debugPrint('[LOC] ⚠️ Existing session found: ${existing.docs.first.id}');
      return existing.docs.first.id;
    }

    final doc = await _db.collection('location_sessions').add({
      'requesterId': currentUser.uid,
      'requesterName': currentUser.displayName ?? 'User',
      'targetId': targetUserId,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'requesterLocation': null,
      'targetLocation': null,
    });

    debugPrint('[LOC] ✅ Location request created: ${doc.id}');
    return doc.id;
  }

  /// Respond to a location request (accept or reject)
  Future<void> respondToRequest(String sessionId, bool accepted) async {
    debugPrint(
        '[LOC] ${accepted ? "✅ Accepting" : "❌ Rejecting"} session: $sessionId');
    await _db.collection('location_sessions').doc(sessionId).update({
      'status': accepted ? 'active' : 'rejected',
    });

    if (accepted) {
      startSharingLocation(sessionId);
    }
  }

  /// End an active session
  Future<void> endSession(String sessionId) async {
    debugPrint('[LOC] 🛑 Ending session: $sessionId');
    stopSharing();
    await _db.collection('location_sessions').doc(sessionId).update({
      'status': 'ended',
    });
  }

  // --- Location Sharing ---

  /// Start streaming GPS to Firestore
  void startSharingLocation(String sessionId) {
    debugPrint('[LOC] 🔄 Starting GPS stream for session: $sessionId');
    final currentUserId = _auth.currentUser!.uid;

    _positionSubscription?.cancel();
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5, // Update every 5 meters
      ),
    ).listen((Position position) {
      debugPrint(
          '[LOC] 📡 GPS update: ${position.latitude}, ${position.longitude}');
      final locationField = _getLocationField(sessionId, currentUserId);

      _db.collection('location_sessions').doc(sessionId).update({
        locationField: {
          'lat': position.latitude,
          'lng': position.longitude,
          'speed': position.speed,
          'heading': position.heading,
          'updatedAt': FieldValue.serverTimestamp(),
        },
      });
    });
  }

  /// Stop sharing location
  void stopSharing() {
    debugPrint('[LOC] ⏹️ Stopping GPS stream');
    _positionSubscription?.cancel();
    _positionSubscription = null;
  }

  /// Determine which field to update based on user role
  String _getLocationField(String sessionId, String currentUserId) {
    // For the GPS stream, we default to requesterLocation
    // The updateMyLocation method properly checks role
    return 'requesterLocation';
  }

  /// Update location for a specific role
  Future<void> updateMyLocation(String sessionId, Position position) async {
    final currentUserId = _auth.currentUser!.uid;
    final doc = await _db.collection('location_sessions').doc(sessionId).get();
    final data = doc.data()!;

    final isRequester = data['requesterId'] == currentUserId;
    final field = isRequester ? 'requesterLocation' : 'targetLocation';
    debugPrint('[LOC] 📝 Updating $field for session $sessionId');

    await _db.collection('location_sessions').doc(sessionId).update({
      field: {
        'lat': position.latitude,
        'lng': position.longitude,
        'speed': position.speed,
        'heading': position.heading,
        'updatedAt': FieldValue.serverTimestamp(),
      },
    });
  }

  // --- Streams ---

  /// Stream of a specific session
  Stream<DocumentSnapshot> getSessionStream(String sessionId) {
    return _db.collection('location_sessions').doc(sessionId).snapshots();
  }

  /// Stream of all active sessions for current user (as requester)
  Stream<QuerySnapshot> getActiveSessionsAsRequester() {
    final currentUserId = _auth.currentUser?.uid;
    debugPrint(
        '[LOC] 👂 Listening for active sessions as REQUESTER: $currentUserId');
    if (currentUserId == null) return const Stream.empty();

    return _db
        .collection('location_sessions')
        .where('requesterId', isEqualTo: currentUserId)
        .where('status', isEqualTo: 'active')
        .snapshots();
  }

  /// Stream of all active sessions for current user (as target)
  Stream<QuerySnapshot> getActiveSessionsAsTarget() {
    final currentUserId = _auth.currentUser?.uid;
    debugPrint(
        '[LOC] 👂 Listening for active sessions as TARGET: $currentUserId');
    if (currentUserId == null) return const Stream.empty();

    return _db
        .collection('location_sessions')
        .where('targetId', isEqualTo: currentUserId)
        .where('status', isEqualTo: 'active')
        .snapshots();
  }

  /// Stream of pending requests FOR the current user
  Stream<QuerySnapshot> getPendingRequestsStream() {
    final currentUserId = _auth.currentUser?.uid;
    debugPrint('[LOC] 👂 Listening for PENDING requests for: $currentUserId');
    if (currentUserId == null) return const Stream.empty();

    return _db
        .collection('location_sessions')
        .where('targetId', isEqualTo: currentUserId)
        .where('status', isEqualTo: 'pending')
        .snapshots();
  }

  // --- Route & ETA ---

  /// Get route polyline and ETA between two points
  Future<Map<String, dynamic>?> getRouteInfo(double originLat, double originLng,
      double destLat, double destLng) async {
    debugPrint(
        '[LOC] 🗺️ Getting route: ($originLat,$originLng) → ($destLat,$destLng)');
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json'
        '?origin=$originLat,$originLng'
        '&destination=$destLat,$destLng'
        '&mode=driving'
        '&key=$_mapsApiKey',
      );

      final response = await http.get(url);
      debugPrint('[LOC] 🗺️ Directions API status: ${response.statusCode}');
      if (response.statusCode != 200) return null;

      final data = json.decode(response.body);
      debugPrint(
          '[LOC] 🗺️ Routes found: ${(data['routes'] as List?)?.length ?? 0}');
      if (data['routes'] == null || (data['routes'] as List).isEmpty) {
        debugPrint('[LOC] ❌ No routes returned. API status: ${data['status']}');
        return null;
      }

      final route = data['routes'][0];
      final leg = route['legs'][0];

      final result = {
        'polyline': route['overview_polyline']['points'] as String,
        'distance': leg['distance']['text'] as String,
        'duration': leg['duration']['text'] as String,
        'durationSeconds': leg['duration']['value'] as int,
      };
      debugPrint(
          '[LOC] ✅ Route: ${result['distance']} / ${result['duration']}');
      return result;
    } catch (e) {
      debugPrint('[LOC] ❌ Error getting route: $e');
      return null;
    }
  }

  void dispose() {
    stopSharing();
  }
}
