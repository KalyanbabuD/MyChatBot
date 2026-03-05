import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:ui' as ui;
import 'file_helper.dart';

/// Helper to get an [ImageProvider] from a [photoUrl] string.
/// Handles both standard URLs (e.g., from Google Sign-In) and Base64 strings (e.g., from manual uploads).
ImageProvider? getProfileImage(String? photoUrl) {
  if (photoUrl == null || photoUrl.isEmpty) return null;

  if (photoUrl.startsWith('http')) {
    return NetworkImage(photoUrl);
  } else {
    try {
      // Basic check for base64: usually long and doesn't contain spaces.
      // If it fails to decode, we fallback to null.
      return MemoryImage(base64Decode(photoUrl));
    } catch (e) {
      debugPrint("Error decoding image: $e");
      return null;
    }
  }
}

class FullScreenImage extends StatelessWidget {
  final ImageProvider image;
  final String title;
  final String heroTag;
  final VoidCallback? onEdit;
  final String? imageUrl;

  const FullScreenImage({
    super.key,
    required this.image,
    required this.heroTag,
    this.title = 'Profile picture',
    this.onEdit,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ClipRRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
            child: AppBar(
              backgroundColor: Colors.white.withOpacity(0.05),
              elevation: 0,
              iconTheme: const IconThemeData(color: Colors.white),
              title: Text(title,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              actions: [
                if (onEdit != null)
                  IconButton(
                    icon: const Icon(Icons.edit_rounded, color: Colors.white),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onEdit!();
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.share_rounded, color: Colors.white),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    // Share functionality could be implemented here
                  },
                ),
                if (imageUrl != null)
                  IconButton(
                    icon:
                        const Icon(Icons.download_rounded, color: Colors.white),
                    onPressed: () {
                      HapticFeedback.heavyImpact();
                      FileHelper.downloadFile(context, imageUrl!,
                          'downloaded_image_${DateTime.now().millisecondsSinceEpoch}.jpg');
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          child: Animate(
            effects: [
              FadeEffect(duration: 600.ms),
              ScaleEffect(begin: const Offset(0.9, 0.9), duration: 600.ms),
            ],
            child: Hero(
              tag: heroTag,
              child: Image(image: image, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }
}
