import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'dart:ui' as ui;

import '../services/chat_service.dart';
import '../models/chat_message.dart';
import '../services/encryption_service.dart';
import '../utils/image_helper.dart';
import '../services/auth_service.dart';
import '../models/app_user.dart';
import '../utils/app_theme.dart';
import 'user_profile_view_screen.dart';

class ChatDetailScreen extends StatefulWidget {
  final String receiverId;
  final String receiverName;

  const ChatDetailScreen({
    super.key,
    required this.receiverId,
    required this.receiverName,
  });

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ChatService _chatService = ChatService();
  final AuthService _authService = AuthService();
  final ScrollController _scrollController = ScrollController();
  AppUser? _receiverUser;

  @override
  void initState() {
    super.initState();
    _markAsRead();
    _loadReceiverDetails();
  }

  void _loadReceiverDetails() async {
    final user = await _authService.getUserDetails(widget.receiverId);
    if (mounted) {
      setState(() {
        _receiverUser = user;
      });
    }
  }

  void _markAsRead() {
    _chatService.markMessagesAsRead(
      FirebaseAuth.instance.currentUser!.uid,
      widget.receiverId,
    );
  }

  void _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isNotEmpty) {
      final senderId = FirebaseAuth.instance.currentUser!.uid;
      _messageController.clear();
      await _chatService.sendMessage(
        widget.receiverId,
        senderId,
        text,
      );
      _scrollToBottom();
    }
  }

  void _sendImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1200,
    );

    if (image != null) {
      final senderId = FirebaseAuth.instance.currentUser!.uid;
      await _chatService.sendImage(
        widget.receiverId,
        senderId,
        image,
      );
      _scrollToBottom();
    }
  }

  void _showFullScreenImage(ImageProvider image,
      {String title = 'Profile picture', String heroTag = 'fullscreen_image'}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FullScreenImage(
          image: image,
          heroTag: heroTag,
          title: title,
        ),
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

//Kkk
  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser!.uid;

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
              iconTheme: const IconThemeData(color: Colors.white),
              titleSpacing: 0,
              title: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => UserProfileViewScreen(
                        uid: widget.receiverId,
                        name: widget.receiverName,
                      ),
                    ),
                  );
                },
                child: Row(
                  children: [
                    Hero(
                      tag: 'profile_${widget.receiverId}',
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: AppTheme.accentIndigo.withOpacity(0.3),
                              width: 1.5),
                        ),
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: AppTheme.surface,
                          backgroundImage:
                              getProfileImage(_receiverUser?.photoUrl),
                          child: (_receiverUser?.photoUrl == null ||
                                  _receiverUser!.photoUrl!.isEmpty)
                              ? const Icon(Icons.person,
                                  color: Colors.white, size: 20)
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.receiverName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                        Text('Online',
                            style: TextStyle(
                                color: AppTheme.accentCyan.withOpacity(0.8),
                                fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          AppTheme.meshBackground(),
          Column(
            children: [
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: _chatService.getMessages(
                      currentUserId, widget.receiverId),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                          child: Text('Error loading messages',
                              style: TextStyle(color: Colors.white)));
                    }
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Center(
                          child: CircularProgressIndicator(
                              color: AppTheme.accentIndigo));
                    }

                    final messages = snapshot.data!.docs;
                    _scrollToBottom();
                    _markAsRead();

                    return ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 120, 16, 20),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final messageData =
                            messages[index].data() as Map<String, dynamic>;
                        final message = ChatMessage.fromMap(messageData,
                            id: messages[index].id);
                        final isMe = message.senderId == currentUserId;
                        final decryptedText =
                            EncryptionService.decryptText(message.text);
                        final isImage = message.type == MessageType.image;

                        return _buildChatBubble(
                                isMe, decryptedText, isImage, message)
                            .animate()
                            .fadeIn(duration: 400.ms)
                            .slideY(begin: 0.1, curve: Curves.easeOutCubic);
                      },
                    );
                  },
                ),
              ),
              _buildMessageInput(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChatBubble(
      bool isMe, String text, bool isImage, ChatMessage message) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: isImage
            ? const EdgeInsets.all(6)
            : const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: isMe
            ? BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    AppTheme.accentIndigo,
                    Color(0xFF818CF8), // Lighter Indigo
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                  bottomLeft: Radius.circular(24),
                ),
                boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
              )
            : AppTheme.glassDecoration(
                opacity: 0.1,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (isImage)
              GestureDetector(
                onTap: () =>
                    _showFullScreenImage(NetworkImage(text), title: 'Photo'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.network(
                    text,
                    width: 260,
                    height: 260,
                    fit: BoxFit.cover,
                  ),
                ),
              )
            else
              Text(
                text,
                style: const TextStyle(
                    color: Colors.white, fontSize: 16, height: 1.4),
              ),
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatTime(message.timestamp),
                  style: TextStyle(
                      color: Colors.white.withOpacity(0.4), fontSize: 10),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  Icon(
                    message.isRead
                        ? Icons.done_all_rounded
                        : Icons.done_rounded,
                    size: 16,
                    color: message.isRead
                        ? AppTheme.accentCyan
                        : Colors.white.withOpacity(0.4),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final date = timestamp.toDate();
    return "${date.hour}:${date.minute.toString().padLeft(2, '0')}";
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      decoration: const BoxDecoration(
        color: Colors.transparent,
      ),
      child: Row(
        children: [
          Expanded(
            child: AppTheme.glassCard(
              borderRadius: BorderRadius.circular(32),
              opacity: 0.12,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      _sendImage();
                    },
                    icon: const Icon(Icons.add_photo_alternate_rounded,
                        color: AppTheme.accentIndigo),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Message...',
                        hintStyle:
                            TextStyle(color: Colors.white.withOpacity(0.3)),
                        border: InputBorder.none,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onSubmitted: (_) {
                        HapticFeedback.lightImpact();
                        _sendMessage();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            height: 54,
            width: 54,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [AppTheme.accentIndigo, AppTheme.accentRose]),
              shape: BoxShape.circle,
              boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
            ),
            child: IconButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                _sendMessage();
              },
              icon:
                  const Icon(Icons.send_rounded, color: Colors.white, size: 22),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.3);
  }
}
