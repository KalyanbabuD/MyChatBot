import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'dart:ui' as ui;
import 'dart:async';

import '../services/chat_service.dart';
import '../models/chat_message.dart';
import '../services/encryption_service.dart';
import '../utils/image_helper.dart';
import '../services/auth_service.dart';
import '../models/app_user.dart';
import '../utils/app_theme.dart';
import 'user_profile_view_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'group_info_screen.dart';

class ChatDetailScreen extends StatefulWidget {
  final String receiverId;
  final String receiverName;
  final bool isGroup;

  const ChatDetailScreen({
    super.key,
    required this.receiverId,
    required this.receiverName,
    this.isGroup = false,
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

  // Swipe-to-reply state
  ChatMessage? _replyMessage;

  // Pagination state
  int _messageLimit = 25;
  List<QueryDocumentSnapshot> _currentMessages = [];

  // Highlight state
  String? _highlightedMessageId;

  // Loading state
  bool _isUploading = false;

  // Typing state
  Timer? _typingTimer;
  bool _isMeTyping = false;

  // Editing state
  String? _editingMessageId;

  @override
  void initState() {
    super.initState();
    _markAsRead();
    _loadReceiverDetails();
    _scrollController.addListener(_onScroll);
    _messageController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _messageController.removeListener(_onTextChanged);
    _typingTimer?.cancel();
    _setTypingStatus(false);
    _scrollController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_messageController.text.isNotEmpty && !_isMeTyping) {
      _setTypingStatus(true);
    } else if (_messageController.text.isEmpty && _isMeTyping) {
      _setTypingStatus(false);
    }

    _typingTimer?.cancel();
    if (_messageController.text.isNotEmpty) {
      _typingTimer = Timer(const Duration(seconds: 2), () {
        _setTypingStatus(false);
      });
    }
  }

  void _setTypingStatus(bool typing) {
    if (_isMeTyping == typing) return;
    _isMeTyping = typing;
    _chatService.setTypingStatus(widget.receiverId, typing,
        isGroup: widget.isGroup);
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      // Load more messages when near top (reversed list)
      setState(() {
        _messageLimit += 25;
      });
    }
  }

  void _scrollToMessage(String messageId) {
    final index = _currentMessages.indexWhere((doc) => doc.id == messageId);
    if (index != -1) {
      _scrollController.animateTo(
        index * 60.0, // Rough estimate, or use a better approach if needed
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
      setState(() {
        _highlightedMessageId = messageId;
      });
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() {
            _highlightedMessageId = null;
          });
        }
      });
    }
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
    final myId = FirebaseAuth.instance.currentUser!.uid;
    _chatService.markMessagesAsRead(myId, widget.receiverId);
    _chatService.markMessagesAsDelivered(myId, widget.receiverId);
  }

  void _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isNotEmpty) {
      final senderId = FirebaseAuth.instance.currentUser!.uid;
      final replyId = _replyMessage?.messageId;
      final replyText = _replyMessage != null
          ? EncryptionService.decryptText(_replyMessage!.text)
          : null;

      _messageController.clear();

      if (_editingMessageId != null) {
        final editingId = _editingMessageId!;
        _cancelEdit();
        await _chatService.updateMessage(
          widget.receiverId,
          senderId,
          editingId,
          text,
        );
      } else {
        _cancelReply();
        await _chatService.sendMessage(
          widget.receiverId,
          senderId,
          text,
          replyToId: replyId,
          replyToText: replyText,
        );
        _scrollToBottom();
      }
    }
  }

  void _onEdit(ChatMessage message) {
    setState(() {
      _editingMessageId = message.messageId;
      _messageController.text = EncryptionService.decryptText(message.text);
      _replyMessage = null; // Can't reply and edit same time
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingMessageId = null;
      _messageController.clear();
    });
  }

  void _onReply(ChatMessage message) {
    setState(() {
      _replyMessage = message;
    });
  }

  void _cancelReply() {
    setState(() {
      _replyMessage = null;
    });
  }

  void _sendImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1200,
    );

    if (image != null) {
      setState(() => _isUploading = true);
      try {
        final senderId = FirebaseAuth.instance.currentUser!.uid;
        await _chatService.sendImage(
          widget.receiverId,
          senderId,
          image,
          isGroup: widget.isGroup,
        );
        _scrollToBottom();
      } catch (e) {
        debugPrint("Error sending image: $e");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error sending image: $e'),
              backgroundColor: AppTheme.accentRose,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isUploading = false);
      }
    }
  }

  Future<void> _pickAndSendFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        setState(() => _isUploading = true);
        final filePath = result.files.single.path!;
        final fileName = result.files.single.name;

        await _chatService.sendFile(
          widget.receiverId,
          FirebaseAuth.instance.currentUser!.uid,
          filePath,
          fileName,
        );
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint("Error picking/sending file: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error sending file: $e'),
            backgroundColor: AppTheme.accentRose,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _openInfo() {
    if (widget.isGroup) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => GroupInfoScreen(groupId: widget.receiverId),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => UserProfileViewScreen(
            uid: widget.receiverId,
            name: widget.receiverName,
          ),
        ),
      );
    }
  }

  void _openFile(String url) async {
    final Uri uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint("Error launching URL: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open file')),
        );
      }
    }
  }

  void _showFullScreenImage(ImageProvider image,
      {String title = 'Photo', String heroTag = 'fullscreen_image'}) {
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
                onTap: _openInfo,
                child: StreamBuilder<DocumentSnapshot>(
                    stream: widget.isGroup
                        ? FirebaseFirestore.instance
                            .collection('groups')
                            .doc(widget.receiverId)
                            .snapshots()
                        : const Stream<DocumentSnapshot>.empty(),
                    builder: (context, groupSnap) {
                      Map<String, dynamic>? gData;
                      if (groupSnap.hasData && groupSnap.data!.exists) {
                        gData = groupSnap.data!.data() as Map<String, dynamic>?;
                      }

                      String? photoUrl;
                      String displayName;

                      if (widget.isGroup) {
                        photoUrl = gData?['groupIcon'];
                        displayName = gData?['name'] ?? widget.receiverName;
                      } else {
                        photoUrl = _receiverUser?.photoUrl;
                        displayName = widget.receiverName;
                      }

                      return Row(
                        children: [
                          Hero(
                            tag: 'profile_${widget.receiverId}',
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: AppTheme.neonGlow((widget.isGroup
                                        ? AppTheme.accentCyan
                                        : AppTheme.accentIndigo)
                                    .withOpacity(0.3)),
                              ),
                              child: CircleAvatar(
                                backgroundColor: Colors.white10,
                                radius: 20,
                                backgroundImage: getProfileImage(photoUrl),
                                child: (photoUrl == null || photoUrl.isEmpty)
                                    ? Icon(
                                        widget.isGroup
                                            ? Icons.groups_2_rounded
                                            : Icons.person,
                                        color: Colors.white24,
                                        size: 20)
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                displayName,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold),
                              ),
                              StreamBuilder<List<String>>(
                                stream: _chatService.getTypingStream(
                                    widget.receiverId,
                                    isGroup: widget.isGroup),
                                builder: (context, snapshot) {
                                  final typingUsers = snapshot.data ?? [];
                                  if (typingUsers.isNotEmpty) {
                                    return Text(
                                      widget.isGroup
                                          ? '${typingUsers.length} typing...'
                                          : 'typing...',
                                      style: const TextStyle(
                                        color: AppTheme.accentCyan,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    );
                                  }
                                  return Text(
                                    widget.isGroup
                                        ? 'Group'
                                        : (_receiverUser?.isOnline ?? false
                                            ? 'Online'
                                            : 'Offline'),
                                    style: TextStyle(
                                      color: widget.isGroup
                                          ? AppTheme.accentCyan
                                          : (_receiverUser?.isOnline ?? false
                                              ? AppTheme.accentCyan
                                              : Colors.white38),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      );
                    }),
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
                  stream: widget.isGroup
                      ? _chatService.getGroupMessages(widget.receiverId,
                          limit: _messageLimit)
                      : _chatService.getMessages(
                          currentUserId, widget.receiverId,
                          limit: _messageLimit),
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
                    _currentMessages = messages;
                    _markAsRead();

                    return ListView.builder(
                      controller: _scrollController,
                      reverse: true, // Newest messages at bottom
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 120),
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
    if (message.isDeleted && !message.deletedForEveryone) {
      // Filter out "Delete for me" messages
      return const SizedBox.shrink();
    }

    final isHighlighted = _highlightedMessageId == message.messageId;

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        if (details.primaryVelocity != null &&
            details.primaryVelocity! < -300) {
          // Swipe left to reply
          HapticFeedback.lightImpact();
          _onReply(message);
        }
      },
      onLongPress: () => _showMessageActions(message),
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!isMe && widget.isGroup)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('users')
                      .doc(message.senderId)
                      .snapshots(),
                  builder: (context, userSnap) {
                    final name = (userSnap.data?.data()
                            as Map<String, dynamic>?)?['displayName'] ??
                        'User';
                    return Text(
                      name,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.5),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    );
                  },
                ),
              ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: isImage && !message.deletedForEveryone
                  ? const EdgeInsets.all(6)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: isMe
                  ? BoxDecoration(
                      gradient: LinearGradient(
                        colors: isHighlighted
                            ? [
                                AppTheme.accentRose.withOpacity(0.8),
                                AppTheme.accentRose.withOpacity(0.6)
                              ]
                            : [
                                AppTheme.accentIndigo,
                                const Color(0xFF818CF8),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                        bottomLeft: Radius.circular(20),
                      ),
                      boxShadow: AppTheme.neonGlow(isHighlighted
                          ? AppTheme.accentRose
                          : AppTheme.accentIndigo),
                    )
                  : AppTheme.glassDecoration(
                      opacity: isHighlighted ? 0.3 : 0.1,
                      borderColor: isHighlighted ? AppTheme.accentRose : null,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                        bottomRight: Radius.circular(20),
                      ),
                    ),
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.75),
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (message.replyToId != null && !message.isDeleted)
                    GestureDetector(
                      onTap: () => _scrollToMessage(message.replyToId!),
                      child: _buildReplyInBubble(message),
                    ),
                  if (message.isDeleted)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.block_rounded,
                            size: 14, color: Colors.white.withOpacity(0.4)),
                        const SizedBox(width: 6),
                        Text(
                          'This message was deleted',
                          style: TextStyle(
                            fontStyle: FontStyle.italic,
                            color: Colors.white.withOpacity(0.4),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    )
                  else if (isImage)
                    GestureDetector(
                      onTap: () => _showFullScreenImage(NetworkImage(text),
                          title: 'Photo',
                          heroTag: 'media_${message.messageId}'),
                      child: Hero(
                        tag: 'media_${message.messageId}',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.network(
                            text,
                            width: 240,
                            height: 240,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return Container(
                                width: 240,
                                height: 240,
                                color: Colors.white.withOpacity(0.05),
                                child: const Center(
                                  child: CircularProgressIndicator(
                                      color: AppTheme.accentIndigo),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                width: 240,
                                height: 240,
                                color: AppTheme.accentRose.withOpacity(0.1),
                                child: const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.error_outline_rounded,
                                        color: AppTheme.accentRose),
                                    SizedBox(height: 8),
                                    Text(
                                      'Failed to load image',
                                      style: TextStyle(
                                          color: AppTheme.accentRose,
                                          fontSize: 12),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    )
                  else if (message.type == MessageType.file)
                    GestureDetector(
                      onTap: () => _openFile(text),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppTheme.accentIndigo.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.description_rounded,
                                  color: AppTheme.accentIndigo, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    message.fileName ?? 'Document',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14),
                                  ),
                                  Text(
                                    'File',
                                    style: TextStyle(
                                        color: Colors.white.withOpacity(0.3),
                                        fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Text(
                      text,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 16, height: 1.4),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatTime(message.timestamp),
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.4), fontSize: 10),
                      ),
                      if (isMe && !message.isDeleted) ...[
                        const SizedBox(width: 4),
                        Icon(
                          message.isRead
                              ? Icons.done_all_rounded
                              : (message.deliveredAt != null
                                  ? Icons.done_all_rounded
                                  : Icons.done_rounded),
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
          ],
        ),
      ),
    );
  }

  Widget _buildReplyInBubble(ChatMessage message) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: AppTheme.accentCyan,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reply',
                    style: TextStyle(
                      color: AppTheme.accentCyan,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    message.replyToText ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.6),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCircularAction(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(0.3),
                  blurRadius: 12,
                  spreadRadius: 2,
                )
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  void _showMessageActions(ChatMessage message) {
    if (message.isDeleted) return;
    HapticFeedback.mediumImpact();

    final isMe = message.senderId == FirebaseAuth.instance.currentUser!.uid;

    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.85),
      builder: (context) => Stack(
        children: [
          // Background blur
          Positioned.fill(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(color: Colors.transparent),
            ),
          ),
          // Actions Cluster
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildCircularAction(
                      Icons.edit_rounded,
                      'Edit',
                      const Color(0xFF5D5D5D),
                      () => _onEdit(message),
                    )
                        .animate()
                        .scale(duration: 300.ms, curve: Curves.easeOutBack)
                        .fadeIn(duration: 200.ms),
                    const SizedBox(width: 25),
                    _buildCircularAction(
                      Icons.reply_rounded,
                      'Reply',
                      const Color(0xFF2C9AFF),
                      () => _onReply(message),
                    )
                        .animate(delay: 100.ms)
                        .scale(duration: 300.ms, curve: Curves.easeOutBack)
                        .fadeIn(duration: 200.ms),
                  ],
                ),
                const SizedBox(height: 30),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildCircularAction(
                      Icons.delete_outline_rounded,
                      'Me',
                      const Color(0xFFFF5252),
                      () => _chatService.deleteMessage(
                          widget.receiverId,
                          FirebaseAuth.instance.currentUser!.uid,
                          message.messageId!,
                          false,
                          isGroup: widget.isGroup),
                    )
                        .animate(delay: 200.ms)
                        .scale(duration: 300.ms, curve: Curves.easeOutBack)
                        .fadeIn(duration: 200.ms),
                    if (isMe) ...[
                      const SizedBox(width: 25),
                      _buildCircularAction(
                        Icons.delete_forever_rounded,
                        'Both',
                        const Color(0xFFD32F2F),
                        () => _chatService.deleteMessage(
                            widget.receiverId,
                            FirebaseAuth.instance.currentUser!.uid,
                            message.messageId!,
                            true,
                            isGroup: widget.isGroup),
                      )
                          .animate(delay: 300.ms)
                          .scale(duration: 300.ms, curve: Curves.easeOutBack)
                          .fadeIn(duration: 200.ms),
                    ],
                  ],
                ),
                const SizedBox(height: 100), // Push up slightly for readability
              ],
            ),
          ),
          // Close area
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(color: Colors.transparent),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final date = timestamp.toDate();
    return "${date.hour}:${date.minute.toString().padLeft(2, '0')}";
  }

  Widget _buildReplyPreview() {
    if (_replyMessage == null) return const SizedBox.shrink();

    final isMe =
        _replyMessage!.senderId == FirebaseAuth.instance.currentUser!.uid;
    final decryptedText = EncryptionService.decryptText(_replyMessage!.text);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: isMe ? AppTheme.accentIndigo : AppTheme.accentCyan,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isMe ? 'You' : widget.receiverName,
                    style: TextStyle(
                      color: isMe ? AppTheme.accentIndigo : AppTheme.accentCyan,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    decryptedText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.6),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: _cancelReply,
              icon: Icon(Icons.close_rounded,
                  color: Colors.white.withOpacity(0.4), size: 20),
            ),
          ],
        ),
      ),
    ).animate().slideY(begin: 0.5, duration: 200.ms);
  }

  Widget _buildEditPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.accentIndigo.withOpacity(0.1),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          const Icon(Icons.edit_rounded,
              color: AppTheme.accentIndigo, size: 16),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Editing message...',
              style: TextStyle(
                color: AppTheme.accentIndigo,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          IconButton(
            onPressed: _cancelEdit,
            icon: Icon(Icons.close_rounded,
                color: Colors.white.withOpacity(0.4), size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageInput() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_replyMessage != null) _buildReplyPreview(),
        if (_editingMessageId != null) _buildEditPreview(),
        if (_isUploading)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: AppTheme.accentIndigo.withOpacity(0.1),
            child: const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.accentIndigo,
                  ),
                ),
                SizedBox(width: 12),
                Text(
                  'Uploading file...',
                  style: TextStyle(color: AppTheme.accentIndigo, fontSize: 12),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          decoration: const BoxDecoration(
            color: Colors.transparent,
          ),
          child: Row(
            children: [
              Expanded(
                child: AppTheme.glassCard(
                  borderRadius: _replyMessage != null
                      ? const BorderRadius.only(
                          bottomLeft: Radius.circular(32),
                          bottomRight: Radius.circular(32),
                        )
                      : BorderRadius.circular(32),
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
                      IconButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _pickAndSendFile();
                        },
                        icon: const Icon(Icons.attach_file_rounded,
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
                  icon: const Icon(Icons.send_rounded,
                      color: Colors.white, size: 22),
                ),
              ),
            ],
          ),
        ),
      ],
    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.3);
  }
}
