import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:geolocator/geolocator.dart';
import '../services/location_service.dart';
import '../utils/app_theme.dart';

class LiveMapScreen extends StatefulWidget {
  const LiveMapScreen({super.key});

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  final LocationService _locationService = LocationService();
  GoogleMapController? _mapController;

  // Map state
  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};
  LatLng? _myPosition;
  String? _activeSessionId;
  String? _routeDuration;
  String? _routeDistance;
  bool _isLoading = true;
  bool _cameraFollowing = true;

  // Custom marker icons
  BitmapDescriptor? _bikeIcon;
  BitmapDescriptor? _homeIcon;

  // Streams
  StreamSubscription? _sessionSubscription;
  StreamSubscription? _targetSessionSubscription;
  StreamSubscription? _pendingSubscription;
  StreamSubscription? _sessionDocSubscription;
  Timer? _locationTimer;

  // Pending requests
  List<Map<String, dynamic>> _pendingRequests = [];

  @override
  void initState() {
    super.initState();
    _createCustomMarkers();
    _initLocation();
    _listenToPendingRequests();
    _listenToActiveSessions();
  }

  @override
  void dispose() {
    _sessionSubscription?.cancel();
    _targetSessionSubscription?.cancel();
    _pendingSubscription?.cancel();
    _sessionDocSubscription?.cancel();
    _locationTimer?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  // --- Custom Marker Creation ---

  Future<void> _createCustomMarkers() async {
    _bikeIcon = await _createCanvasIcon(
      label: '🏍',
      bgColor: AppTheme.accentIndigo,
    );
    _homeIcon = await _createCanvasIcon(
      label: '📍',
      bgColor: Colors.greenAccent,
    );
    if (mounted) setState(() {});
  }

  Future<BitmapDescriptor> _createCanvasIcon({
    required String label,
    required Color bgColor,
  }) async {
    const double size = 56;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);

    // Draw shadow
    final shadowPaint = Paint()
      ..color = bgColor.withOpacity(0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(
        const Offset(size / 2, size / 2 + 2), size / 2, shadowPaint);

    // Draw circle background
    final Paint bgPaint = Paint()..color = bgColor;
    canvas.drawCircle(const Offset(size / 2, size / 2), size / 2, bgPaint);

    // Draw white border
    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(
        const Offset(size / 2, size / 2), size / 2 - 1.5, borderPaint);

    // Draw emoji/text label
    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    textPainter.text = TextSpan(
      text: label,
      style: const TextStyle(fontSize: 24),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        (size - textPainter.width) / 2,
        (size - textPainter.height) / 2,
      ),
    );

    // Draw pointer triangle at bottom
    final pointerPaint = Paint()..color = bgColor;
    final path = Path()
      ..moveTo(size / 2 - 7, size - 4)
      ..lineTo(size / 2, size + 10)
      ..lineTo(size / 2 + 7, size - 4)
      ..close();
    canvas.drawPath(path, pointerPaint);

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), (size + 12).toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);

    return BitmapDescriptor.bytes(byteData!.buffer.asUint8List());
  }

  // --- Location Init ---

  Future<void> _initLocation() async {
    debugPrint('[MAP] Initializing location...');
    final position = await _locationService.getCurrentPosition();
    if (position != null && mounted) {
      setState(() {
        _myPosition = LatLng(position.latitude, position.longitude);
        _isLoading = false;
      });
      debugPrint(
          '[MAP] ✅ Got position: ${position.latitude}, ${position.longitude}');
    } else if (mounted) {
      setState(() => _isLoading = false);
      debugPrint('[MAP] ❌ No position available');
    }
  }

  // --- Streams ---

  void _listenToPendingRequests() {
    _pendingSubscription =
        _locationService.getPendingRequestsStream().listen((snapshot) {
      debugPrint('[MAP] 📩 Pending requests: ${snapshot.docs.length}');
      if (mounted) {
        setState(() {
          _pendingRequests = snapshot.docs
              .map((doc) => {
                    'id': doc.id,
                    ...doc.data() as Map<String, dynamic>,
                  })
              .toList();
        });
      }
    });
  }

  void _listenToActiveSessions() {
    // Listen to sessions where I'm the requester
    _sessionSubscription =
        _locationService.getActiveSessionsAsRequester().listen((snapshot) {
      debugPrint('[MAP] 🔵 Active as REQUESTER: ${snapshot.docs.length}');
      _handleActiveSession(snapshot);
    });

    // Listen to sessions where I'm the target
    _targetSessionSubscription =
        _locationService.getActiveSessionsAsTarget().listen((snapshot) {
      debugPrint('[MAP] 🟢 Active as TARGET: ${snapshot.docs.length}');
      _handleActiveSession(snapshot);
    });
  }

  void _handleActiveSession(QuerySnapshot snapshot) {
    if (snapshot.docs.isEmpty) {
      return;
    }

    final doc = snapshot.docs.first;
    final data = doc.data() as Map<String, dynamic>;
    final sessionId = doc.id;

    if (_activeSessionId != sessionId) {
      debugPrint('[MAP] 🆕 New active session: $sessionId');
      _activeSessionId = sessionId;
      _startLocationUpdates(sessionId);
      _listenToSessionDoc(sessionId);
    }

    if (mounted) {
      _updateMapMarkers(data);
    }
  }

  /// Listen to the session document for status changes (e.g. ended)
  void _listenToSessionDoc(String sessionId) {
    _sessionDocSubscription?.cancel();
    _sessionDocSubscription =
        _locationService.getSessionStream(sessionId).listen((docSnapshot) {
      if (!docSnapshot.exists) return;
      final data = docSnapshot.data() as Map<String, dynamic>;
      final status = data['status'] ?? '';

      if (status == 'ended' || status == 'rejected') {
        debugPrint('[MAP] 🛑 Session $sessionId is $status — clearing map');
        _clearSession();
      }
    });
  }

  void _clearSession() {
    _locationTimer?.cancel();
    _sessionDocSubscription?.cancel();
    if (mounted) {
      setState(() {
        _activeSessionId = null;
        _markers = {};
        _polylines = {};
        _routeDuration = null;
        _routeDistance = null;
      });
    }
  }

  void _startLocationUpdates(String sessionId) {
    debugPrint('[MAP] ⏱️ Starting location timer for session $sessionId');
    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
      if (_activeSessionId != sessionId) {
        timer.cancel();
        return;
      }
      final position = await _locationService.getCurrentPosition();
      if (position != null) {
        debugPrint(
            '[MAP] 📡 Updating my location: ${position.latitude}, ${position.longitude}');
        await _locationService.updateMyLocation(sessionId, position);
        if (mounted) {
          setState(() {
            _myPosition = LatLng(position.latitude, position.longitude);
          });
        }
      }
    });
  }

  // --- Map Markers ---

  Future<void> _updateMapMarkers(Map<String, dynamic> data) async {
    final currentUserId = FirebaseAuth.instance.currentUser!.uid;
    final isRequester = data['requesterId'] == currentUserId;

    final myLoc =
        isRequester ? data['requesterLocation'] : data['targetLocation'];
    final otherLoc =
        isRequester ? data['targetLocation'] : data['requesterLocation'];

    if (myLoc == null && otherLoc == null) return;

    final markers = <Marker>{};

    if (myLoc != null) {
      final myLatLng = LatLng(
        (myLoc['lat'] as num).toDouble(),
        (myLoc['lng'] as num).toDouble(),
      );
      markers.add(Marker(
        markerId: const MarkerId('me'),
        position: myLatLng,
        icon: _bikeIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        infoWindow: const InfoWindow(title: 'You'),
        anchor: const Offset(0.5, 0.9),
        rotation: (myLoc['heading'] as num?)?.toDouble() ?? 0,
      ));
      _myPosition = myLatLng;

      // Follow camera to my position
      if (_cameraFollowing && _mapController != null) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLng(myLatLng),
        );
      }
    }

    if (otherLoc != null) {
      final otherLatLng = LatLng(
        (otherLoc['lat'] as num).toDouble(),
        (otherLoc['lng'] as num).toDouble(),
      );
      markers.add(Marker(
        markerId: const MarkerId('other'),
        position: otherLatLng,
        icon: _homeIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        infoWindow: InfoWindow(
          title: isRequester ? 'Friend' : (data['requesterName'] ?? 'Friend'),
        ),
        anchor: const Offset(0.5, 0.9),
      ));

      // Get route if both locations exist
      if (myLoc != null) {
        _fetchRoute(
          (myLoc['lat'] as num).toDouble(),
          (myLoc['lng'] as num).toDouble(),
          otherLatLng.latitude,
          otherLatLng.longitude,
        );
      }
    }

    if (mounted) {
      setState(() {
        _markers = markers;
      });

      // Auto-fit camera to both markers on first load
      if (markers.length == 2 && _cameraFollowing) {
        _fitMarkers(markers);
        _cameraFollowing = false; // Stop auto-fit after first time
      }
    }
  }

  Future<void> _fetchRoute(
      double oLat, double oLng, double dLat, double dLng) async {
    final routeInfo =
        await _locationService.getRouteInfo(oLat, oLng, dLat, dLng);
    if (routeInfo == null) return;

    final polylinePoints = PolylinePoints();
    final result = polylinePoints.decodePolyline(routeInfo['polyline']);

    final polylineCoords =
        result.map((p) => LatLng(p.latitude, p.longitude)).toList();

    if (mounted) {
      setState(() {
        _routeDuration = routeInfo['duration'];
        _routeDistance = routeInfo['distance'];
        _polylines = {
          Polyline(
            polylineId: const PolylineId('route'),
            points: polylineCoords,
            color: AppTheme.accentIndigo,
            width: 5,
            patterns: [PatternItem.dash(20), PatternItem.gap(10)],
          ),
        };
      });
    }
  }

  void _fitMarkers(Set<Marker> markers) {
    if (_mapController == null) return;
    final positions = markers.map((m) => m.position).toList();
    final bounds = LatLngBounds(
      southwest: LatLng(
        positions.map((p) => p.latitude).reduce((a, b) => a < b ? a : b),
        positions.map((p) => p.longitude).reduce((a, b) => a < b ? a : b),
      ),
      northeast: LatLng(
        positions.map((p) => p.latitude).reduce((a, b) => a > b ? a : b),
        positions.map((p) => p.longitude).reduce((a, b) => a > b ? a : b),
      ),
    );
    _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 80));
  }

  // --- End Session ---

  Future<void> _endSession() async {
    if (_activeSessionId == null) {
      debugPrint('[MAP] ❌ No active session to end');
      return;
    }
    HapticFeedback.heavyImpact();

    final sessionId = _activeSessionId!;
    debugPrint('[MAP] 🛑 Ending session: $sessionId');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('End Location Sharing?',
            style: TextStyle(color: Colors.white)),
        content: const Text('This will stop sharing location for both users.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL',
                style: TextStyle(color: AppTheme.accentIndigo)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('END', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _locationService.endSession(sessionId);
      _clearSession();
      debugPrint('[MAP] ✅ Session ended and cleared');
    }
  }

  void _recenterCamera() {
    if (_myPosition != null && _mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: _myPosition!, zoom: 16),
        ),
      );
    }
  }

  // --- BUILD ---

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Map or loading
        if (_isLoading)
          const Center(
            child: CircularProgressIndicator(color: AppTheme.accentIndigo),
          )
        else if (_myPosition == null)
          _buildNoLocationView()
        else
          _buildMap(),

        // Pending requests overlay
        if (_pendingRequests.isNotEmpty) _buildPendingRequestsBanner(),

        // ETA card
        if (_activeSessionId != null && _routeDuration != null) _buildETACard(),

        // Status chip when active but no route yet
        if (_activeSessionId != null && _routeDuration == null)
          Positioned(
            bottom: 160,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xDD1a1a2e),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.greenAccent.withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.greenAccent),
                  ),
                  SizedBox(width: 12),
                  Text('Waiting for both locations...',
                      style: TextStyle(color: Colors.white70, fontSize: 14)),
                ],
              ),
            ).animate().fadeIn(),
          ),

        // Re-center FAB
        if (_myPosition != null && _activeSessionId != null)
          Positioned(
            bottom: 90,
            left: 16,
            child: FloatingActionButton.small(
              heroTag: 'recenter',
              backgroundColor: const Color(0xDD1a1a2e),
              onPressed: _recenterCamera,
              child: const Icon(Icons.my_location_rounded,
                  color: AppTheme.accentCyan, size: 20),
            ).animate().fadeIn().scale(),
          ),

        // End session button
        if (_activeSessionId != null)
          Positioned(
            bottom: 90,
            right: 16,
            child: FloatingActionButton.extended(
              heroTag: 'endsession',
              backgroundColor: Colors.redAccent.withOpacity(0.9),
              icon: const Icon(Icons.stop_rounded, color: Colors.white),
              label: const Text('End', style: TextStyle(color: Colors.white)),
              onPressed: _endSession,
            ).animate().fadeIn().scale(),
          ),
      ],
    );
  }

  Widget _buildNoLocationView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.location_off_rounded,
              size: 80, color: Colors.white.withOpacity(0.2)),
          const SizedBox(height: 16),
          const Text(
            'Location access needed',
            style: TextStyle(
                color: Colors.white70,
                fontSize: 18,
                fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Enable location to use live tracking',
            style: TextStyle(color: Colors.white38, fontSize: 14),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () async {
              await Geolocator.openLocationSettings();
              _initLocation();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentIndigo,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.settings, color: Colors.white),
            label: const Text('Open Settings',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: _myPosition!,
        zoom: 15,
      ),
      markers: _markers,
      polylines: _polylines,
      myLocationEnabled: true,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: true,
      style: _darkMapStyle,
      onMapCreated: (controller) {
        _mapController = controller;
      },
      onCameraMoveStarted: () {
        // User manually moved camera — stop auto-follow
        _cameraFollowing = false;
      },
    );
  }

  Widget _buildPendingRequestsBanner() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppTheme.accentIndigo.withOpacity(0.9),
              AppTheme.accentRose.withOpacity(0.7),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: _pendingRequests.map((req) {
            return Row(
              children: [
                const Icon(Icons.location_on_rounded,
                    color: Colors.white, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${req['requesterName'] ?? 'Someone'} wants to share location',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14),
                      ),
                      const Text('Tap to accept or reject',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.check_circle_rounded,
                      color: Colors.greenAccent, size: 32),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    _locationService.respondToRequest(req['id'], true);
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.cancel_rounded,
                      color: Colors.redAccent, size: 32),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    _locationService.respondToRequest(req['id'], false);
                  },
                ),
              ],
            );
          }).toList(),
        ),
      ).animate().slideY(begin: -1).fadeIn(),
    );
  }

  Widget _buildETACard() {
    return Positioned(
      bottom: 160,
      left: 16,
      right: 16,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xDD1a1a2e),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.accentIndigo.withOpacity(0.3)),
          boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo.withOpacity(0.2)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.accentIndigo.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.two_wheeler_rounded,
                  color: AppTheme.accentCyan, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _routeDuration ?? '',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    _routeDistance ?? '',
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ],
              ),
            ),
            const Icon(Icons.navigation_rounded,
                color: AppTheme.accentIndigo, size: 28),
          ],
        ),
      ).animate().fadeIn().slideY(begin: 0.3),
    );
  }

  // Dark map style JSON
  static const String _darkMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#1d2c4d"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#8ec3b9"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#1a3646"}]},
  {"featureType": "administrative.country", "elementType": "geometry.stroke", "stylers": [{"color": "#4b6878"}]},
  {"featureType": "land_parcel", "elementType": "labels.text.fill", "stylers": [{"color": "#64779e"}]},
  {"featureType": "poi", "elementType": "geometry", "stylers": [{"color": "#283d6a"}]},
  {"featureType": "poi", "elementType": "labels.text.fill", "stylers": [{"color": "#6f9ba5"}]},
  {"featureType": "poi.park", "elementType": "geometry.fill", "stylers": [{"color": "#023e58"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#304a7d"}]},
  {"featureType": "road", "elementType": "labels.text.fill", "stylers": [{"color": "#98a5be"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#2c6675"}]},
  {"featureType": "road.highway", "elementType": "geometry.stroke", "stylers": [{"color": "#255763"}]},
  {"featureType": "transit", "elementType": "labels.text.fill", "stylers": [{"color": "#98a5be"}]},
  {"featureType": "transit.line", "elementType": "geometry.fill", "stylers": [{"color": "#283d6a"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0e1626"}]},
  {"featureType": "water", "elementType": "labels.text.fill", "stylers": [{"color": "#4e6d70"}]}
]
''';
}
