import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:ui' as ui;

class AppTheme {
  // Colors - Deep Space Palette
  static const Color background = Color(0xFF020617);
  static const Color surface = Color(0xFF0F172A);
  static const Color accentIndigo = Color(0xFF6366F1);
  static const Color accentRose = Color(0xFFF43F5E);
  static const Color accentCyan = Color(0xFF22D3EE);
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Color(0xFF94A3B8);

  static Color white10pc = Colors.white.withOpacity(0.1);
  static Color white05pc = Colors.white.withOpacity(0.05);
  static Color white02pc = Colors.white.withOpacity(0.02);

  // Ultra-Premium Glows
  static List<BoxShadow> neonGlow(Color color) => [
        BoxShadow(
            color: color.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 5)),
        BoxShadow(
            color: color.withOpacity(0.1),
            blurRadius: 30,
            offset: const Offset(0, 10)),
      ];

  // Glassmorphism Constants
  static BoxDecoration glassDecoration({
    double blur = 12.0,
    double opacity = 0.05,
    BorderRadius? borderRadius,
    Color? borderColor,
  }) {
    return BoxDecoration(
      color: Colors.white.withOpacity(opacity),
      borderRadius: borderRadius ?? BorderRadius.circular(24),
      border: Border.all(
        color: borderColor ?? Colors.white.withOpacity(0.12),
        width: 0.8,
      ),
    );
  }

  // Premium Glass Card Wrapper
  static Widget glassCard(
      {required Widget child,
      BorderRadius? borderRadius,
      double opacity = 0.05}) {
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration:
              glassDecoration(opacity: opacity, borderRadius: borderRadius),
          child: child,
        ),
      ),
    );
  }

  // Animated Mesh Gradient Background with Floating Orbs
  static Widget meshBackground() {
    return const _AnimatedMesh();
  }

  static Widget _blurCircle(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color,
            color.withOpacity(0),
          ],
        ),
      ),
    );
  }

  // Modern Dark Theme Data
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accentIndigo,
        brightness: Brightness.dark,
        surface: surface,
      ),
      textTheme:
          GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme).copyWith(
        displayLarge: GoogleFonts.outfit(
          fontWeight: FontWeight.w900,
          color: textPrimary,
          letterSpacing: -1,
        ),
        titleLarge: GoogleFonts.outfit(
          fontWeight: FontWeight.w700,
          color: textPrimary,
          letterSpacing: -0.5,
        ),
        bodyMedium: GoogleFonts.inter(
          color: textPrimary,
          height: 1.5,
        ),
        bodySmall: GoogleFonts.inter(
          color: textSecondary,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: textPrimary,
          letterSpacing: -0.5,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentIndigo,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        ),
      ),
    );
  }
}

class _AnimatedMesh extends StatelessWidget {
  const _AnimatedMesh();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.background,
      ),
      child: Stack(
        children: [
          // Slow Base Gradients
          Positioned(
            top: -150,
            right: -150,
            child: AppTheme._blurCircle(
                    AppTheme.accentIndigo.withOpacity(0.15), 450)
                .animate(
                    onPlay: (controller) => controller.repeat(reverse: true))
                .move(
                    duration: 15.seconds,
                    begin: const Offset(-40, -40),
                    end: const Offset(40, 40),
                    curve: Curves.easeInOut),
          ),
          Positioned(
            bottom: -100,
            left: -100,
            child: AppTheme._blurCircle(
                    AppTheme.accentRose.withOpacity(0.12), 400)
                .animate(
                    onPlay: (controller) => controller.repeat(reverse: true))
                .move(
                    duration: 12.seconds,
                    begin: const Offset(40, 0),
                    end: const Offset(-40, 60),
                    curve: Curves.easeInOut),
          ),
          Positioned(
            top: 300,
            left: -150,
            child: AppTheme._blurCircle(
                    AppTheme.accentCyan.withOpacity(0.08), 350)
                .animate(
                    onPlay: (controller) => controller.repeat(reverse: true))
                .move(
                    duration: 18.seconds,
                    begin: const Offset(0, -60),
                    end: const Offset(60, 30),
                    curve: Curves.easeInOut),
          ),

          // Floating Fast Orbs (Depth)
          Positioned(
            top: 100,
            left: 50,
            child: AppTheme._blurCircle(
                    AppTheme.accentCyan.withOpacity(0.03), 100)
                .animate(
                    onPlay: (controller) => controller.repeat(reverse: true))
                .move(
                    duration: 5.seconds,
                    begin: const Offset(-50, 0),
                    end: const Offset(50, 100),
                    curve: Curves.easeInOutQuint),
          ),
          Positioned(
            bottom: 200,
            right: 50,
            child: AppTheme._blurCircle(
                    AppTheme.accentRose.withOpacity(0.03), 120)
                .animate(
                    onPlay: (controller) => controller.repeat(reverse: true))
                .move(
                    duration: 7.seconds,
                    begin: const Offset(50, -50),
                    end: const Offset(-50, 50),
                    curve: Curves.easeInOutQuint),
          ),
        ],
      ),
    );
  }
}
