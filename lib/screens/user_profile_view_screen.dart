import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:ui' as ui;

import '../services/auth_service.dart';
import '../models/app_user.dart';
import '../utils/image_helper.dart';
import '../utils/app_theme.dart';

class UserProfileViewScreen extends StatelessWidget {
  final String uid;
  final String name;

  const UserProfileViewScreen({
    super.key,
    required this.uid,
    required this.name,
  });

  @override
  Widget build(BuildContext context) {
    final AuthService authService = AuthService();

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ClipRRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: AppBar(
              backgroundColor: Colors.white.withOpacity(0.05),
              elevation: 0,
              title: Text(name,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              iconTheme: const IconThemeData(color: Colors.white),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          AppTheme.meshBackground(),
          FutureBuilder<AppUser?>(
            future: authService.getUserDetails(uid),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(
                        color: AppTheme.accentIndigo));
              }

              final user = snapshot.data;
              final photoUrl = user?.photoUrl;
              final about = user?.about ?? 'Stay connected with Trending Chat.';
              final email = user?.email ?? '';

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 120, 24, 24),
                child: Column(
                  children: [
                    // Profile Image Section
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
                        ),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            final image = getProfileImage(photoUrl);
                            if (image != null) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => FullScreenImage(
                                    image: image,
                                    heroTag: 'profile_$uid',
                                    title: name,
                                  ),
                                ),
                              );
                            }
                          },
                          child: Hero(
                            tag: 'profile_$uid',
                            child: CircleAvatar(
                              radius: 80,
                              backgroundColor: AppTheme.surface,
                              backgroundImage: getProfileImage(photoUrl),
                              child: (photoUrl == null || photoUrl.isEmpty)
                                  ? const Icon(Icons.person,
                                      size: 80, color: Colors.white10)
                                  : null,
                            ),
                          ),
                        ),
                      )
                          .animate()
                          .scale(duration: 800.ms, curve: Curves.easeOutBack)
                          .fadeIn(),
                    ),
                    const SizedBox(height: 54),

                    // Info Items
                    _buildModernInfoItem(
                      icon: Icons.info_outline_rounded,
                      label: 'ABOUT',
                      value: about,
                    ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.1),

                    const SizedBox(height: 20),

                    _buildModernInfoItem(
                      icon: Icons.alternate_email_rounded,
                      label: 'EMAIL ADDRESS',
                      value: email,
                    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.1),

                    const SizedBox(height: 48),

                    // Action Button
                    Container(
                      width: double.infinity,
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [
                          AppTheme.accentIndigo,
                          AppTheme.accentRose
                        ]),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
                      ),
                      child: ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.chat_bubble_outline_rounded,
                            size: 20),
                        label: const Text('SEND MESSAGE',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                        ),
                      ),
                    ).animate().fadeIn(delay: 600.ms).scale(),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildModernInfoItem(
      {required IconData icon, required String label, required String value}) {
    return AppTheme.glassCard(
      borderRadius: BorderRadius.circular(28),
      opacity: 0.08,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon,
                    color: AppTheme.accentIndigo.withOpacity(0.8), size: 16),
                const SizedBox(width: 12),
                Text(label,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.3),
                        fontSize: 11,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 12),
            Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
