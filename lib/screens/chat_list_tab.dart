import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/chat_service.dart';
import 'chat_detail_screen.dart';
import 'user_profile_view_screen.dart';
import '../utils/image_helper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../utils/app_theme.dart';

class ChatListTab extends StatelessWidget {
  const ChatListTab({super.key});

  @override
  Widget build(BuildContext context) {
    final chatService = ChatService();
    final currentUser = FirebaseAuth.instance.currentUser;

    return StreamBuilder<QuerySnapshot>(
      stream: chatService.getUsersStream(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text(
              'Error loading chats',
              style: TextStyle(color: AppTheme.accentRose),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppTheme.accentIndigo),
          );
        }

        final documents = snapshot.data!.docs;
        final users =
            documents.where((doc) => doc.id != currentUser?.uid).toList();

        if (users.isEmpty && documents.isNotEmpty) {
          // We might not have users in the collection anymore due to privacy
          // but we can show recent chat rooms or a placeholder
        }

        if (users.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.message_outlined,
                    color: AppTheme.textSecondary.withOpacity(0.2), size: 64),
                const SizedBox(height: 16),
                const Text(
                  'No conversations yet',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 18),
                ),
              ],
            ),
          ).animate().fadeIn();
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(
              20, 10, 20, 120), // Bottom padding for floating nav
          itemCount: users.length,
          itemBuilder: (context, index) {
            final userData = users[index].data() as Map<String, dynamic>;
            final displayName = userData['displayName'] ??
                'User ${users[index].id.substring(0, 5)}';
            final email = userData['email'] ?? 'Encrypted User';

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: AppTheme.glassCard(
                borderRadius: BorderRadius.circular(24),
                opacity: 0.06,
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => UserProfileViewScreen(
                            uid: users[index].id,
                            name: displayName,
                          ),
                        ),
                      );
                    },
                    child: Hero(
                      tag: 'profile_${users[index].id}',
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: AppTheme.neonGlow(
                              AppTheme.accentIndigo.withOpacity(0.4)),
                        ),
                        child: CircleAvatar(
                          backgroundColor: AppTheme.surface,
                          radius: 30,
                          backgroundImage:
                              getProfileImage(userData['photoUrl']),
                          child: (userData['photoUrl'] == null ||
                                  userData['photoUrl'].isEmpty)
                              ? const Icon(Icons.person,
                                  color: Colors.white24, size: 30)
                              : null,
                        ),
                      ),
                    ),
                  ),
                  title: Text(
                    displayName,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 18,
                        ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      email,
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  trailing: _buildUnreadBadge(chatService, users[index].id),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatDetailScreen(
                          receiverId: users[index].id,
                          receiverName: displayName,
                        ),
                      ),
                    );
                  },
                ),
              ),
            )
                .animate()
                .fadeIn(delay: (index * 80).ms, duration: 500.ms)
                .scale(begin: const Offset(0.9, 0.9), curve: Curves.easeOutBack)
                .slideX(begin: 0.1, curve: Curves.easeOutCubic);
          },
        );
      },
    );
  }

  Widget _buildUnreadBadge(ChatService chatService, String userId) {
    return StreamBuilder<int>(
      stream: chatService.getUnreadCountStream(userId),
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        if (count == 0) {
          return const Icon(Icons.chevron_right_rounded,
              color: AppTheme.textSecondary);
        }
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [AppTheme.accentIndigo, AppTheme.accentRose]),
            borderRadius: BorderRadius.circular(14),
            boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
          ),
          child: Text(
            count.toString(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        );
      },
    );
  }
}
