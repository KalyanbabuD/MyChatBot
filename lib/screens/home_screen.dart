import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'create_group_screen.dart';
import 'chat_list_tab.dart';
import 'ai_chat_tab.dart';
import 'profile_screen.dart';
import 'live_map_screen.dart';

import '../models/app_user.dart';
import '../services/ai_service.dart';
import '../utils/image_helper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../utils/app_theme.dart';

import 'music/music_home_screen.dart';

class HomeScreen extends StatefulWidget {
  final int initialTab;
  const HomeScreen({super.key, this.initialTab = 0});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _currentIndex = widget.initialTab;
  late final PageController _pageController =
      PageController(initialPage: widget.initialTab);
  final AuthService _authService = AuthService();
  final AIService _aiService = AIService();
  int _selectedFilterIndex = 0;

  // Movable FAB Position
  Offset _fabPosition = const Offset(0, 0);
  bool _isFabInitialized = false;
  final List<String> _filters = [
    'All',
    'Favorites',
    'Work',
    'Groups',
    'Communities'
  ];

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
    return PopScope(
        canPop: _currentIndex == 0,
        onPopInvoked: (didPop) {
          if (didPop) return;
          if (_currentIndex != 0) {
            _onNavTap(0);
          }
        },
        child: Scaffold(
          extendBody: true,
          body: Stack(
            children: [
              AppTheme.meshBackground(),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (!_isFabInitialized) {
                    _fabPosition = Offset(
                        constraints.maxWidth - 80, constraints.maxHeight - 180);
                    _isFabInitialized = true;
                  }
                  return Stack(
                    children: [
                      SafeArea(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHeader(),
                            Expanded(
                              child: PageView(
                                controller: _pageController,
                                onPageChanged: _onPageChanged,
                                physics: const NeverScrollableScrollPhysics(),
                                children: [
                                  _buildChatsTab(),
                                  const AIChatTab(),
                                  const LiveMapScreen(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Movable FAB
                      Positioned(
                        left: _fabPosition.dx,
                        top: _fabPosition.dy,
                        child: GestureDetector(
                          onPanUpdate: (details) {
                            setState(() {
                              _fabPosition += details.delta;

                              // Keep inside screen bounds
                              double x = _fabPosition.dx
                                  .clamp(20.0, constraints.maxWidth - 70.0);
                              double y = _fabPosition.dy
                                  .clamp(100.0, constraints.maxHeight - 160.0);
                              _fabPosition = Offset(x, y);
                            });
                          },
                          child: FloatingActionButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const MusicHomeScreen()),
                              );
                            },
                            backgroundColor: AppTheme.accentIndigo,
                            child: const Icon(Icons.music_note,
                                color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 30,
                child: AppTheme.glassCard(
                  borderRadius: BorderRadius.circular(32),
                  opacity: _currentIndex == 2 ? 0.85 : 0.12,
                  child: _buildBottomNav(),
                ),
              ),
            ],
          ),
        ));
  }

  Widget _buildHeader() {
    return StreamBuilder<AppUser?>(
      stream: _authService.getUserDataStream(),
      builder: (context, snapshot) {
        if (_currentIndex == 2) return const SizedBox.shrink();
        final user = snapshot.data;
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _currentIndex == 0
                        ? 'Messages'
                        : _currentIndex == 1
                            ? 'AI Assistant'
                            : 'Live Map',
                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                          fontSize: 32,
                          height: 1.1,
                        ),
                  )
                      .animate()
                      .fadeIn(delay: 100.ms, duration: 400.ms)
                      .slideX(begin: -0.1),
                  if (user != null)
                    Text(
                      "Hello, ${user.displayName.split(' ')[0]} 👋",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        letterSpacing: 0.5,
                      ),
                    ).animate().fadeIn(delay: 300.ms),
                ],
              ),
              Row(
                children: [
                  if (_currentIndex == 1)
                    _headerIcon(Icons.cleaning_services_rounded,
                        onTap: _showClearChatDialog),
                  if (_currentIndex == 0)
                    _headerIcon(Icons.group_add_rounded, onTap: () {
                      HapticFeedback.mediumImpact();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const CreateGroupScreen()),
                      );
                    }),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const ProfileScreen()),
                      );
                    },
                    child: Hero(
                      tag: 'profile_hero',
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: AppTheme.accentIndigo.withOpacity(0.3),
                              width: 1.5),
                          boxShadow: AppTheme.neonGlow(
                              AppTheme.accentIndigo.withOpacity(0.2)),
                        ),
                        child: CircleAvatar(
                          radius: 20,
                          backgroundColor: AppTheme.surface,
                          backgroundImage: getProfileImage(user?.photoUrl),
                          child: (user?.photoUrl == null ||
                                  user!.photoUrl!.isEmpty)
                              ? const Icon(Icons.person,
                                  color: Colors.white, size: 20)
                              : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ).animate().fadeIn(delay: 200.ms).scale(),
            ],
          ),
        );
      },
    );
  }

  void _showClearChatDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Clear History?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
            'This will permanently delete all your AI chat messages.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL',
                style: TextStyle(
                    color: AppTheme.accentIndigo, fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(context);
              await _aiService.clearHistory();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('AI Chat history cleared'),
                  backgroundColor: AppTheme.accentIndigo,
                ),
              );
            },
            child: const Text('CLEAR',
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _headerIcon(IconData icon, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _buildChatsTab() {
    return Column(
      children: [
        const SizedBox(height: 20),
        _buildFilterChips(),
        Expanded(
          child: ChatListTab(filter: _filters[_selectedFilterIndex]),
        ),
      ],
    );
  }

  Widget _buildFilterChips() {
    return SizedBox(
      height: 40,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: _filters.length,
        itemBuilder: (context, index) {
          final isSelected = _selectedFilterIndex == index;
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _selectedFilterIndex = index;
                });
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withOpacity(0.15)
                      : Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? Colors.white.withOpacity(0.2)
                        : Colors.transparent,
                  ),
                ),
                child: Text(
                  _filters[index],
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withOpacity(0.4),
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ).animate().fadeIn(delay: 500.ms);
  }

  Widget _buildBottomNav() {
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Sliding Indicator
          AnimatedAlign(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutBack,
            alignment: Alignment(
              _currentIndex == 0
                  ? -0.8
                  : _currentIndex == 1
                      ? 0
                      : 0.8,
              0,
            ),
            child: Container(
              width: MediaQuery.of(context).size.width * 0.22,
              height: 45,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.accentIndigo
                        .withOpacity(_currentIndex != 2 ? 0.4 : 1),
                    AppTheme.accentCyan
                        .withOpacity(_currentIndex != 2 ? 0.2 : 1),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.accentIndigo.withOpacity(0.2),
                    blurRadius: 15,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          // Icons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _navItem(0, Icons.chat_bubble_outline_rounded,
                  Icons.chat_bubble_rounded, 'Chats'),
              _navItem(1, Icons.auto_awesome_outlined,
                  Icons.auto_awesome_rounded, 'AI'),
              _navItem(2, Icons.map_outlined, Icons.map_rounded, 'Map'),
            ],
          ),
        ],
      ),
    ).animate().slideY(begin: 1, duration: 800.ms, curve: Curves.easeOutQuart);
  }

  Widget _navItem(int index, IconData icon, IconData activeIcon, String label) {
    final isSelected = _currentIndex == index;

    return GestureDetector(
      onTap: () => _onNavTap(index),
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: MediaQuery.of(context).size.width * 0.1,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSelected ? activeIcon : icon,
              color: isSelected ? Colors.white : AppTheme.textSecondary,
              size: 26,
            ).animate(target: isSelected ? 1 : 0).scale(
                begin: const Offset(0.85, 0.85), end: const Offset(1.1, 1.1)),
            if (isSelected)
              Text(
                label,
                style: TextStyle(
                  color: index == 2 ? Colors.white : Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ).animate().fadeIn().scale(begin: const Offset(0.8, 0.8)),
          ],
        ),
      ),
    );
  }
}
