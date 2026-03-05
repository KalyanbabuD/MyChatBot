import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:crop_your_image/crop_your_image.dart';

class CustomCropScreen extends StatefulWidget {
  final Uint8List imageBytes;

  const CustomCropScreen({super.key, required this.imageBytes});

  @override
  State<CustomCropScreen> createState() => _CustomCropScreenState();
}

class _CustomCropScreenState extends State<CustomCropScreen> {
  final CropController _controller = CropController();
  bool _isCropping = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            /// Crop Area
            Padding(
              padding: const EdgeInsets.all(10),
              child: Crop(
                image: widget.imageBytes,
                controller: _controller,
                aspectRatio: 1,
                baseColor: Colors.black,
                maskColor: Colors.black.withOpacity(0.6),
                onCropped: (image) {
                  Navigator.pop(context, image);
                },
              ),
            ),

            /// Close button
            Positioned(
              top: 10,
              left: 10,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(context),
              ),
            ),

            /// Done button
            Positioned(
              top: 10,
              right: 10,
              child: IconButton(
                icon: const Icon(Icons.check, color: Colors.white, size: 28),
                onPressed: () {
                  setState(() => _isCropping = true);
                  _controller.crop();
                },
              ),
            ),

            /// Loading indicator
            if (_isCropping)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }
}
