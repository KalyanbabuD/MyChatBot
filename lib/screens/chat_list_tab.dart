import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/chat_service.dart';
import '../models/chat_message.dart';
import '../services/encryption_service.dart';
import 'chat_detail_screen.dart';
import 'user_profile_view_screen.dart';
import '../utils/image_helper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../utils/app_theme.dart';
import 'package:intl/intl.dart';

class ChatListTab extends StatelessWidget {
  final String filter;
  const ChatListTab({super.key, this.filter = 'All'});

  String _formatDateTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final now = DateTime.now();
    final date = timestamp.toDate();
    final diff = now.difference(date);

    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return DateFormat.Hm().format(date);
    if (diff.inDays < 7) return DateFormat.E().format(date);
    return DateFormat.yMd().format(date);
  }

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

        final users = snapshot.data!.docs.where((doc) {
          if (doc.id == currentUser?.uid) return false;
          if (filter == 'All') return true;

          final data = doc.data() as Map<String, dynamic>;
          if (filter == 'Favorites') return data['isFavorite'] == true;
          if (filter == 'Work') return data['category'] == 'Work';
          if (filter == 'Groups') return data['isGroup'] == true;
          if (filter == 'Communities') return data['isCommunity'] == true;
          return false;
        }).toList();

        if (users.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  filter == 'All'
                      ? Icons.chat_bubble_outline_rounded
                      : filter == 'Favorites'
                          ? Icons.star_outline_rounded
                          : filter == 'Work'
                              ? Icons.work_outline_rounded
                              : filter == 'Groups'
                                  ? Icons.groups_2_outlined
                                  : Icons.public_outlined,
                  color: Colors.white.withOpacity(0.05),
                  size: 80,
                ),
                const SizedBox(height: 16),
                Text(
                  filter == 'All' ? 'No messages yet' : 'No $filter found',
                  style: const TextStyle(color: Colors.white24, fontSize: 16),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 120),
          itemCount: users.length,
          itemBuilder: (context, index) {
            final userData = users[index].data() as Map<String, dynamic>;
            final userId = users[index].id;
            final displayName = userData['displayName'] ?? 'User';

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StreamBuilder<ChatMessage?>(
                stream: chatService.getLastMessageStream(userId),
                builder: (context, msgSnapshot) {
                  final lastMsg = msgSnapshot.data;
                  String preview = 'No messages yet';
                  if (lastMsg != null) {
                    if (lastMsg.type == MessageType.image) {
                      preview = '📷 Photo';
                    } else {
                      preview = EncryptionService.decryptText(lastMsg.text);
                    }
                  }

                  return AppTheme.glassCard(
                    borderRadius: BorderRadius.circular(24),
                    opacity: 0.06,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      leading: GestureDetector(
                        onTap: () {
                          final image = getProfileImage(userData['photoUrl']);
                          if (image != null) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FullScreenImage(
                                  image: image,
                                  heroTag: 'profile_$userId',
                                  title: displayName,
                                ),
                              ),
                            );
                          } else {
                            // If no photo, still open profile details
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => UserProfileViewScreen(
                                  uid: userId,
                                  name: displayName,
                                ),
                              ),
                            );
                          }
                        },
                        child: Hero(
                          tag: 'profile_$userId',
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
                          preview,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _formatDateTime(lastMsg?.timestamp),
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.3),
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 4),
                          _buildUnreadBadge(chatService, userId),
                        ],
                      ),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ChatDetailScreen(
                              receiverId: userId,
                              receiverName: displayName,
                            ),
                          ),
                        );
                      },
                    ),
                  )
                      .animate()
                      .fadeIn(delay: (index * 80).ms, duration: 500.ms)
                      .scale(
                        begin: const Offset(0.9, 0.9),
                        curve: Curves.easeOutBack,
                      );
                },
              ),
            );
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
