import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'chat_list_tab.dart';
import 'ai_chat_tab.dart';
import 'profile_screen.dart';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../utils/app_theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  final PageController _pageController = PageController();
  final AuthService _authService = AuthService();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  void _onNavTap(int index) {
    HapticFeedback.lightImpact();
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true, // Allows content behind bottom nav
      body: Stack(
        children: [
          // 1. Mesh Background
          AppTheme.meshBackground(),

          // 2. Main Content
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: _onPageChanged,
                    children: const [
                      ChatListTab(),
                      AIChatTab(),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 3. Floating Glass Bottom Nav
          Positioned(
            left: 20,
            right: 20,
            bottom: 30,
            child: _buildBottomNav(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _currentIndex == 0 ? 'Messages' : 'AI Assistant',
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      fontSize: 32,
                      height: 1.1,
                    ),
              )
                  .animate()
                  .fadeIn(delay: 100.ms, duration: 400.ms)
                  .slideX(begin: -0.1),
            ],
          ),
          IconButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ProfileScreen()),
              );
            },
            icon: Container(
              padding: const EdgeInsets.all(10),
              decoration: AppTheme.glassDecoration(
                  opacity: 0.1, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.person_3, color: Colors.white, size: 20),
            ),
          ).animate().fadeIn(delay: 200.ms).scale(),
        ],
      ),
    );
  }

  Widget _buildBottomNav() {
    return AppTheme.glassCard(
      borderRadius: BorderRadius.circular(32),
      opacity: 0.08,
      child: Container(
        height: 85,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _navItem(0, Icons.chat_bubble_outline_rounded,
                Icons.chat_bubble_rounded, 'Chats'),
            _navItem(1, Icons.auto_awesome_outlined, Icons.auto_awesome_rounded,
                'AI'),
            _navItem(2, Icons.power_settings_new_rounded,
                Icons.power_settings_new_rounded, 'Logout',
                isAction: true),
          ],
        ),
      ),
    ).animate().slideY(begin: 1, duration: 800.ms, curve: Curves.easeOutQuart);
  }

  Widget _navItem(int index, IconData icon, IconData activeIcon, String label,
      {bool isAction = false}) {
    final isSelected = _currentIndex == index;

    return GestureDetector(
      onTap: () {
        if (isAction) {
          HapticFeedback.heavyImpact();
          _authService.signOut();
        } else {
          _onNavTap(index);
        }
      },
      child: AnimatedContainer(
        duration: 300.ms,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: isSelected
            ? BoxDecoration(
                color: AppTheme.accentIndigo.withOpacity(0.12),
                borderRadius: BorderRadius.circular(24),
                boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? activeIcon : icon,
              color: isSelected ? Colors.white : AppTheme.textSecondary,
              size: 28,
            )
                .animate(target: isSelected ? 1 : 0)
                .scale(begin: const Offset(0.8, 0.8), end: const Offset(1, 1)),
          ],
        ),
      ),
    );
  }
}
