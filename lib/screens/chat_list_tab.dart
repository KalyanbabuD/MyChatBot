import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:rxdart/rxdart.dart';
import '../services/chat_service.dart';
import '../models/chat_message.dart';
import '../models/group_model.dart';
import '../services/encryption_service.dart';
import 'chat_detail_screen.dart';
import 'user_profile_view_screen.dart';
import '../utils/image_helper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../utils/app_theme.dart';
import 'package:intl/intl.dart';

class ChatListTab extends StatefulWidget {
  final String filter;
  const ChatListTab({super.key, this.filter = 'All'});

  @override
  State<ChatListTab> createState() => _ChatListTabState();
}

class _ChatListTabState extends State<ChatListTab> {
  final TextEditingController _searchController = TextEditingController();
  final ChatService _chatService = ChatService();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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
    final currentUser = FirebaseAuth.instance.currentUser;

    return Column(
      children: [
        _buildSearchBar(),
        Expanded(
          child: StreamBuilder<List<dynamic>>(
            stream: CombineLatestStream.combine2<QuerySnapshot, List<GroupChat>,
                List<dynamic>>(
              _chatService.getUsersStream(),
              _chatService.getGroupsStream().handleError((error) {
                debugPrint("Groups stream error: $error");
                return <GroupChat>[];
              }),
              (userSnap, groups) {
                final List<dynamic> combined = [];

                // Add Users (P2P)
                for (var doc in userSnap.docs) {
                  if (doc.id != currentUser?.uid) {
                    final data = doc.data() as Map<String, dynamic>;
                    data['id'] = doc.id;
                    data['isGroupConversation'] = false;

                    final name = (data['displayName'] ?? 'User').toLowerCase();
                    if (_searchQuery.isEmpty || name.contains(_searchQuery)) {
                      combined.add(data);
                    }
                  }
                }

                // Add Groups
                for (var group in groups) {
                  final data = group.toMap();
                  data['id'] = group.groupId;
                  data['isGroupConversation'] = true;

                  final name = group.name.toLowerCase();
                  if (_searchQuery.isEmpty || name.contains(_searchQuery)) {
                    combined.add(data);
                  }
                }

                // Filter logic
                var filtered = combined.where((item) {
                  if (widget.filter == 'All') return true;
                  if (widget.filter == 'Favorites') {
                    return item['isFavorite'] == true;
                  }
                  if (widget.filter == 'Work') {
                    return item['category'] == 'Work';
                  }
                  if (widget.filter == 'Groups') {
                    return item['isGroupConversation'] == true;
                  }
                  if (widget.filter == 'Communities') {
                    return item['isCommunity'] == true;
                  }
                  return false;
                }).toList();

                // Sort by last message time
                filtered.sort((a, b) {
                  final Timestamp timeA =
                      (a['lastMessageTime'] as Timestamp?) ?? Timestamp(0, 0);
                  final Timestamp timeB =
                      (b['lastMessageTime'] as Timestamp?) ?? Timestamp(0, 0);
                  return timeB.compareTo(timeA);
                });

                return filtered;
              },
            ),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            color: Colors.white24, size: 48),
                        const SizedBox(height: 16),
                        Text('Error loading chats: ${snapshot.error}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(
                        color: AppTheme.accentIndigo));
              }

              final chats = snapshot.data ?? [];
              if (chats.isEmpty) {
                return _buildEmptyState();
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 120),
                itemCount: chats.length,
                itemBuilder: (context, index) =>
                    _buildChatTile(context, chats[index], index),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: AppTheme.glassCard(
        borderRadius: BorderRadius.circular(20),
        opacity: 0.05,
        child: TextField(
          controller: _searchController,
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: InputDecoration(
            hintText: 'Search conversations...',
            hintStyle: const TextStyle(color: Colors.white24),
            prefixIcon: const Icon(Icons.search_rounded, color: Colors.white24),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: Colors.white24, size: 20),
                    onPressed: () => _searchController.clear(),
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    ).animate().fadeIn().slideY(begin: -0.1);
  }

  Widget _buildChatTile(BuildContext context, dynamic item, int index) {
    final bool isGroup = item['isGroupConversation'] == true;
    final String id = item['id'];
    final String name =
        isGroup ? item['name'] : (item['displayName'] ?? 'User');
    final String? photoUrl = isGroup ? item['groupIcon'] : item['photoUrl'];

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StreamBuilder<ChatMessage?>(
        stream: isGroup
            ? Stream.value(null)
            : _chatService.getLastMessageStream(id),
        builder: (context, msgSnapshot) {
          final lastMsg = msgSnapshot.data;
          String preview = isGroup
              ? (item['lastMessage'] != ""
                  ? EncryptionService.decryptText(item['lastMessage'])
                  : 'No messages yet')
              : (lastMsg != null
                  ? (lastMsg.type == MessageType.image
                      ? '📷 Photo'
                      : EncryptionService.decryptText(lastMsg.text))
                  : 'No messages yet');

          Timestamp? time =
              isGroup ? item['lastMessageTime'] : lastMsg?.timestamp;

          final currentUserId = FirebaseAuth.instance.currentUser?.uid;
          final isGroupAdmin = isGroup &&
              currentUserId != null &&
              (item['admins'] as List?)?.contains(currentUserId) == true;

          Widget tile = AppTheme.glassCard(
            borderRadius: BorderRadius.circular(24),
            opacity: 0.06,
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: GestureDetector(
                onTap: () {
                  if (isGroup) return;
                  final image = getProfileImage(photoUrl);
                  if (image != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => FullScreenImage(
                          image: image,
                          heroTag: 'profile_$id',
                          title: name,
                        ),
                      ),
                    );
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            UserProfileViewScreen(uid: id, name: name),
                      ),
                    );
                  }
                },
                child: Hero(
                  tag: 'profile_$id',
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: AppTheme.neonGlow((isGroup
                                  ? AppTheme.accentCyan
                                  : AppTheme.accentIndigo)
                              .withOpacity(0.4)),
                        ),
                        child: CircleAvatar(
                          backgroundColor: AppTheme.surface,
                          radius: 30,
                          backgroundImage: getProfileImage(photoUrl),
                          child: (photoUrl == null || photoUrl.isEmpty)
                              ? Icon(
                                  isGroup
                                      ? Icons.groups_2_rounded
                                      : Icons.person,
                                  color: Colors.white24,
                                  size: 30)
                              : null,
                        ),
                      ),
                      if (!isGroup && (item['isOnline'] ?? false))
                        Positioned(
                          right: 2,
                          bottom: 2,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: AppTheme.accentCyan,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.black, width: 2),
                              boxShadow: AppTheme.neonGlow(AppTheme.accentCyan),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (isGroup)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.accentCyan.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('GROUP',
                          style: TextStyle(
                              color: AppTheme.accentCyan,
                              fontSize: 8,
                              fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  preview,
                  style: const TextStyle(color: Colors.white38, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatDateTime(time),
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.3), fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  if (!isGroup) _buildUnreadBadge(_chatService, id),
                ],
              ),
              onLongPress: () {
                HapticFeedback.heavyImpact();
                // For groups, only admins can delete
                if (isGroup && !isGroupAdmin) return;

                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: const Color(0xFF1A1A2E),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    title: Text(
                      isGroup ? 'Delete Group?' : 'Delete Chat?',
                      style: const TextStyle(color: Colors.white),
                    ),
                    content: Text(
                      isGroup
                          ? 'This will permanently delete "$name" and all its messages for everyone.'
                          : 'This will delete all messages with "$name".',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('CANCEL',
                            style: TextStyle(color: AppTheme.accentIndigo)),
                      ),
                      TextButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          if (isGroup) {
                            await _chatService.deleteGroup(id);
                          } else {
                            await _chatService.deleteChat(id);
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('"$name" deleted'),
                                backgroundColor: const Color(0xDD1a1a2e),
                              ),
                            );
                          }
                        },
                        child: const Text('DELETE',
                            style: TextStyle(color: Colors.redAccent)),
                      ),
                    ],
                  ),
                );
              },
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ChatDetailScreen(
                      receiverId: id,
                      receiverName: name,
                      isGroup: isGroup,
                    ),
                  ),
                );
              },
            ),
          );

          return tile
              .animate()
              .fadeIn(delay: (index * 80).ms, duration: 500.ms)
              .scale(begin: const Offset(0.9, 0.9), curve: Curves.easeOutBack);
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _searchQuery.isNotEmpty
                ? Icons.search_off_rounded
                : (widget.filter == 'All'
                    ? Icons.chat_bubble_outline_rounded
                    : Icons.filter_list_off_rounded),
            color: Colors.white.withOpacity(0.05),
            size: 80,
          ),
          const SizedBox(height: 16),
          Text(
            _searchQuery.isNotEmpty
                ? 'No chats match "$_searchQuery"'
                : (widget.filter == 'All'
                    ? 'No messages yet'
                    : 'No ${widget.filter} found'),
            style: const TextStyle(color: Colors.white24, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildUnreadBadge(ChatService chatService, String userId) {
    return StreamBuilder<int>(
      stream: chatService.getUnreadCountStream(userId),
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        if (count == 0) {
          return const Icon(Icons.chevron_right_rounded, color: Colors.white10);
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
                color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
          ),
        );
      },
    );
  }
}
