import 'package:chatbot/screens/custom_crop_screen.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'dart:ui' as ui;
import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/chat_service.dart';
import '../models/chat_message.dart';
import '../services/encryption_service.dart';
import '../utils/image_helper.dart';
import '../services/auth_service.dart';
import '../models/app_user.dart';
import '../services/location_service.dart';
import '../utils/app_theme.dart';
import 'user_profile_view_screen.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'group_info_screen.dart';
import '../utils/file_helper.dart';
import 'home_screen.dart';
// import 'full_screen_image.dart'; // Already covered by image_helper.dart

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

  // Emoji state
  bool _showEmojiPicker = false;
  final FocusNode _focusNode = FocusNode();

  // Wallpaper state
  String? _wallpaperUrl;

  @override
  void initState() {
    super.initState();
    _markAsRead();
    _loadReceiverDetails();
    _loadWallpaper();
    _scrollController.addListener(_onScroll);
    _messageController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _messageController.removeListener(_onTextChanged);
    _typingTimer?.cancel();
    _setTypingStatus(false);
    _messageController.dispose();
    _focusNode.dispose();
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

  Future<String?> _cropImage(String path) async {
    try {
      final bytes = await File(path).readAsBytes();

      final croppedBytes = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CustomCropScreen(imageBytes: bytes),
        ),
      );

      if (croppedBytes == null) return null;

      final tempDir = await getTemporaryDirectory();
      final filePath =
          '${tempDir.path}/cropped_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await File(filePath).writeAsBytes(croppedBytes);

      return filePath;
    } catch (e) {
      debugPrint("Crop error: $e");
      return null;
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
      final croppedPath = await _cropImage(image.path);
      if (croppedPath == null) return;

      bool isViewOnce = false;

      // Show view-once choice dialog
      if (mounted) {
        final result = await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              backgroundColor: const Color(0xFF1A1A1A),
              title: const Text('Send Image',
                  style: TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(File(croppedPath)),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Text('View Once',
                          style: TextStyle(color: Colors.white70)),
                      const Spacer(),
                      Switch(
                        value: isViewOnce,
                        onChanged: (val) =>
                            setDialogState(() => isViewOnce = val),
                        activeColor: AppTheme.accentCyan,
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, null),
                  child: const Text('Cancel',
                      style: TextStyle(color: Colors.white38)),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentIndigo,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const Text('Send'),
                ),
              ],
            ),
          ),
        );

        if (result != true) return;
      }

      setState(() => _isUploading = true);
      try {
        final senderId = FirebaseAuth.instance.currentUser!.uid;
        await _chatService.sendImage(
          widget.receiverId,
          senderId,
          XFile(croppedPath),
          isGroup: widget.isGroup,
          isViewOnce: isViewOnce,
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
      {String title = 'Photo',
      String heroTag = 'fullscreen_image',
      String? imageUrl}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FullScreenImage(
          image: image,
          heroTag: heroTag,
          title: title,
          imageUrl: imageUrl,
        ),
      ),
    );
  }

  void _pickWallpaper() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);

    if (image == null) return;

    // Read image bytes
    final bytes = await File(image.path).readAsBytes();

    // Open your custom crop screen
    final croppedBytes = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomCropScreen(imageBytes: bytes),
      ),
    );

    if (croppedBytes == null) return;

    setState(() => _isUploading = true);

    try {
      // Save cropped image locally
      final appDir = await getApplicationDocumentsDirectory();
      final localPath = '${appDir.path}/wallpaper_${widget.receiverId}.jpg';

      final file = await File(localPath).writeAsBytes(croppedBytes);

      // Upload to Firebase
      final url = await _chatService.uploadWallpaper(
        widget.receiverId,
        FirebaseAuth.instance.currentUser!.uid,
        file.path,
        isGroup: widget.isGroup,
      );

      setState(() => _wallpaperUrl = url);

      // Save locally for faster loading
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('wallpaper_${widget.receiverId}', localPath);
    } catch (e) {
      debugPrint("Error setting wallpaper: $e");
    } finally {
      setState(() => _isUploading = false);
    }
  }

  void _loadWallpaper() async {
    try {
      // Try local cache first for instant loading
      final prefs = await SharedPreferences.getInstance();
      final localPath = prefs.getString('wallpaper_${widget.receiverId}');
      if (localPath != null && File(localPath).existsSync()) {
        if (mounted) {
          setState(() => _wallpaperUrl = localPath);
        }
        return;
      }

      // Fall back to network
      final url = await _chatService.getWallpaper(
        widget.receiverId,
        FirebaseAuth.instance.currentUser!.uid,
        isGroup: widget.isGroup,
      );
      if (mounted) {
        setState(() => _wallpaperUrl = url);
      }
    } catch (e) {
      debugPrint("Error loading wallpaper: $e");
    }
  }

  Future<void> _removeWallpaper() async {
    final currentUserId = FirebaseAuth.instance.currentUser!.uid;

    setState(() => _isUploading = true);

    try {
      // Remove from backend
      await _chatService.removeWallpaper(
        widget.receiverId,
        currentUserId,
        isGroup: widget.isGroup,
      );

      // Remove from local cache
      final prefs = await SharedPreferences.getInstance();
      const cacheKey = 'wallpaper_\${widget.receiverId}';
      final localPath = prefs.getString(cacheKey);

      if (localPath != null) {
        try {
          final file = File(localPath);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (e) {
          debugPrint("Error deleting local wallpaper: \$e");
        }
        await prefs.remove(cacheKey);
      }

      if (mounted) {
        setState(() => _wallpaperUrl = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Wallpaper removed'),
            backgroundColor: Color(0xDD1a1a2e),
          ),
        );
      }
    } catch (e) {
      debugPrint("Error removing wallpaper: \$e");
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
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
              backgroundColor: AppTheme.accentIndigo.withOpacity(.5),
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
                          GestureDetector(
                            onTap: () {
                              if (photoUrl != null && photoUrl.isNotEmpty) {
                                _showFullScreenImage(
                                  getProfileImage(photoUrl)!,
                                  title: displayName,
                                  heroTag: 'profile_${widget.receiverId}',
                                  imageUrl: photoUrl,
                                );
                              }
                            },
                            child: Hero(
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
              actions: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.wallpaper_rounded),
                  color: const Color(0xFF1a1a2e),
                  onSelected: (value) {
                    if (value == 'change') {
                      _pickWallpaper();
                    } else if (value == 'remove') {
                      _removeWallpaper();
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: 'change',
                      child: Text('Change Wallpaper',
                          style: TextStyle(color: Colors.white)),
                    ),
                    const PopupMenuItem<String>(
                      value: 'remove',
                      child: Text('Remove Wallpaper',
                          style: TextStyle(color: Colors.redAccent)),
                    ),
                  ],
                ),
                if (!widget.isGroup)
                  IconButton(
                    icon: const Icon(Icons.share_location_rounded),
                    onPressed: () async {
                      HapticFeedback.mediumImpact();

                      // Confirmation dialog
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: const Color(0xFF1A1A2E),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                          title: const Row(
                            children: [
                              Icon(Icons.share_location_rounded,
                                  color: AppTheme.accentIndigo, size: 28),
                              SizedBox(width: 10),
                              Text('Live Location',
                                  style: TextStyle(color: Colors.white)),
                            ],
                          ),
                          content: Text(
                            'Share your live location with ${widget.receiverName}?',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel',
                                  style:
                                      TextStyle(color: AppTheme.accentIndigo)),
                            ),
                            ElevatedButton.icon(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    AppTheme.accentIndigo.withOpacity(0.3),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.send_rounded,
                                  color: Colors.white, size: 16),
                              label: const Text('Share',
                                  style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      );

                      if (confirmed != true) return;

                      final locService = LocationService();
                      final hasPermission =
                          await locService.checkAndRequestPermission();
                      if (!hasPermission) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Location permission needed'),
                              backgroundColor: Color(0xDDff4757),
                            ),
                          );
                        }
                        return;
                      }
                      final sessionId = await locService
                          .sendLocationRequest(widget.receiverId);
                      // Send a location request message in chat
                      final currentUserId =
                          FirebaseAuth.instance.currentUser!.uid;
                      await _chatService.sendLocationRequestMessage(
                        widget.receiverId,
                        currentUserId,
                        sessionId,
                      );
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: _openInfo,
                ),
              ],
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          if (_wallpaperUrl != null)
            Positioned.fill(
              child: _wallpaperUrl!.startsWith('/')
                  ? Image.file(
                      File(_wallpaperUrl!),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          AppTheme.meshBackground(),
                    )
                  : Image.network(
                      _wallpaperUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          AppTheme.meshBackground(),
                    ),
            )
          else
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
                        final isNewest =
                            index == 0; // Newest message since reverse: true

                        return _buildChatBubble(
                                isMe, decryptedText, isImage, message, isNewest)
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

  Widget _buildChatBubble(bool isMe, String text, bool isImage,
      ChatMessage message, bool isNewest) {
    if (message.isDeleted && !message.deletedForEveryone) {
      return const SizedBox.shrink();
    }

    final isHighlighted = _highlightedMessageId == message.messageId;

    return Padding(
      padding: EdgeInsets.only(
          bottom: 12, left: isMe ? 64 : 16, right: isMe ? 16 : 64),
      child: GestureDetector(
        onHorizontalDragEnd: (details) {
          if (details.primaryVelocity != null &&
              details.primaryVelocity! < -300) {
            HapticFeedback.lightImpact();
            _onReply(message);
          }
        },
        onLongPress: () => _showMessageActions(message),
        child: Row(
          mainAxisAlignment:
              isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe && widget.isGroup) ...[
              CircleAvatar(
                radius: 12,
                backgroundColor: AppTheme.accentCyan.withOpacity(0.2),
                child: Text(
                  message.senderName?[0].toUpperCase() ?? '?',
                  style: const TextStyle(
                      color: AppTheme.accentCyan,
                      fontSize: 10,
                      fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(isMe ? 20 : 0),
                      bottomRight: Radius.circular(isMe ? 0 : 20),
                    ),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: isMe
                              ? const Color(0xCC1a1a2e)
                              : const Color(0xB3121220),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(20),
                            topRight: const Radius.circular(20),
                            bottomLeft: Radius.circular(isMe ? 20 : 0),
                            bottomRight: Radius.circular(isMe ? 0 : 20),
                          ),
                          border: Border.all(
                            color: isHighlighted
                                ? AppTheme.accentRose
                                : (isMe
                                    ? AppTheme.accentIndigo.withOpacity(0.4)
                                    : Colors.white.withOpacity(0.15)),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isMe && widget.isGroup)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  message.senderName ?? 'User',
                                  style: const TextStyle(
                                      color: AppTheme.accentCyan,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11),
                                ),
                              ),
                            if (message.replyToId != null)
                              _buildReplyInBubble(message),
                            if (message.isDeleted)
                              Text(
                                message.deletedForEveryone
                                    ? 'This message was deleted'
                                    : 'You deleted this message',
                                style: TextStyle(
                                    color: Colors.white.withOpacity(0.3),
                                    fontSize: 14,
                                    fontStyle: FontStyle.italic),
                              )
                            else if (isImage)
                              if (message.isViewOnce)
                                _buildViewOnceImage(message, text)
                              else
                                _buildStandardImage(message, text)
                            else if (message.type == MessageType.file)
                              _buildFileBubble(message, text)
                            else if (message.type ==
                                MessageType.locationRequest)
                              _buildLocationRequestCard(message, isMe)
                            else if (isNewest && !isMe)
                              TweenAnimationBuilder<int>(
                                tween: IntTween(begin: 0, end: text.length),
                                duration:
                                    Duration(milliseconds: text.length * 30),
                                builder: (context, value, child) {
                                  return Text(
                                    text.substring(0, value),
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        height: 1.4),
                                  );
                                },
                              )
                            else
                              Text(
                                text,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    height: 1.4),
                              ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _formatTime(message.timestamp),
                                  style: TextStyle(
                                      color: Colors.white.withOpacity(0.4),
                                      fontSize: 10),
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
                    ),
                  ),
                  if (message.reactions != null &&
                      message.reactions!.isNotEmpty)
                    Positioned(
                      bottom: -10,
                      right: isMe ? 10 : null,
                      left: !isMe ? 10 : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2A2A2A),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.1)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            )
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: message.reactions!.entries.map((e) {
                            return Text(e.value,
                                style: const TextStyle(fontSize: 14));
                          }).toList(),
                        ),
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

  Widget _buildViewOnceImage(ChatMessage message, String text) {
    return GestureDetector(
      onTap: message.isViewed
          ? null
          : () async {
              final ids = [
                FirebaseAuth.instance.currentUser!.uid,
                widget.receiverId
              ];
              ids.sort();
              final chatRoomId = ids.join('_');

              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => FullScreenImage(
                    image: NetworkImage(text),
                    heroTag: 'media_${message.messageId}',
                    title: 'View Once Photo',
                    imageUrl: text,
                  ),
                ),
              );

              String actualRoomId =
                  widget.isGroup ? widget.receiverId : chatRoomId;
              _chatService.markMessageAsViewed(actualRoomId, message.messageId!,
                  isGroup: widget.isGroup);
            },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (message.isViewed ? Colors.grey : AppTheme.accentCyan)
                    .withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Text(
                "1",
                style: TextStyle(
                  color: message.isViewed ? Colors.grey : AppTheme.accentCyan,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              message.isViewed ? 'Opened' : 'Photo',
              style: TextStyle(
                color: message.isViewed ? Colors.white38 : Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStandardImage(ChatMessage message, String text) {
    return GestureDetector(
      onTap: () => _showFullScreenImage(NetworkImage(text),
          title: 'Photo',
          heroTag: 'media_${message.messageId}',
          imageUrl: text),
      child: Hero(
        tag: 'media_${message.messageId}',
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 250,
            maxHeight: 300,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.network(
              text,
              width: 250,
              height: 200,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Container(
                  width: 250,
                  height: 200,
                  color: Colors.white.withOpacity(0.05),
                  child: Center(
                    child: CircularProgressIndicator(
                      value: loadingProgress.expectedTotalBytes != null
                          ? loadingProgress.cumulativeBytesLoaded /
                              loadingProgress.expectedTotalBytes!
                          : null,
                      color: AppTheme.accentCyan,
                    ),
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  width: 250,
                  height: 200,
                  color: AppTheme.accentRose.withOpacity(0.1),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline_rounded,
                          color: AppTheme.accentRose),
                      SizedBox(height: 8),
                      Text(
                        'Failed to load image',
                        style:
                            TextStyle(color: AppTheme.accentRose, fontSize: 12),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFileBubble(ChatMessage message, String text) {
    return Container(
      constraints:
          BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xCC1a1a2e),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withOpacity(0.1),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () => _openFile(text),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.accentIndigo.withOpacity(0.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.insert_drive_file_rounded,
                            color: AppTheme.accentIndigo,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                message.fileName ?? 'Document',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Tap to preview',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.4),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  height: 1,
                  color: Colors.white.withOpacity(0.05),
                ),
                InkWell(
                  onTap: () => FileHelper.downloadFile(
                    context,
                    text,
                    message.fileName ?? 'document.pdf',
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.download_for_offline_rounded,
                          size: 20,
                          color: AppTheme.accentCyan.withOpacity(0.8),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'DOWNLOAD',
                          style: TextStyle(
                            color: AppTheme.accentCyan,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLocationRequestCard(ChatMessage message, bool isMe) {
    final sessionId = message.text; // Session ID stored as text (not encrypted)
    final locService = LocationService();

    return StreamBuilder<DocumentSnapshot>(
      stream: locService.getSessionStream(sessionId),
      builder: (context, snapshot) {
        String status = 'pending';
        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          status = data['status'] ?? 'pending';
        }

        IconData icon;
        Color iconColor;
        String label;

        switch (status) {
          case 'active':
            icon = Icons.share_location_rounded;
            iconColor = Colors.greenAccent;
            label = 'Location sharing active';
            break;
          case 'rejected':
            icon = Icons.location_off_rounded;
            iconColor = Colors.redAccent;
            label = 'Location request declined';
            break;
          case 'ended':
            icon = Icons.location_off_rounded;
            iconColor = Colors.white38;
            label = 'Location sharing ended';
            break;
          default:
            icon = Icons.share_location_rounded;
            iconColor = AppTheme.accentIndigo;
            label = isMe ? 'Location request sent' : 'Wants to share location';
        }

        return Container(
          width: 220,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: iconColor.withOpacity(0.3)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(icon, color: iconColor, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: iconColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Buttons based on status
              if (status == 'pending' && !isMe)
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          locService.respondToRequest(sessionId, true);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.greenAccent.withOpacity(0.2),
                          foregroundColor: Colors.greenAccent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        child: const Text('Accept',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          locService.respondToRequest(sessionId, false);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent.withOpacity(0.2),
                          foregroundColor: Colors.redAccent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        child: const Text('Reject',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ),
                  ],
                )
              else if (status == 'active')
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const HomeScreen(initialTab: 2),
                        ),
                        (route) => false,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentIndigo.withOpacity(0.3),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    icon: const Icon(Icons.map_rounded, size: 18),
                    label: const Text('View on Map',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                )
              else if (status == 'pending' && isMe)
                const Text('Waiting for response...',
                    style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                        fontStyle: FontStyle.italic)),
            ],
          ),
        );
      },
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

  Widget _buildReactionPicker(ChatMessage message) {
    final emojis = ['❤️', '😂', '😮', '😢', '😡', '👍'];
    final ids = [FirebaseAuth.instance.currentUser!.uid, widget.receiverId];
    ids.sort();
    final chatRoomId = ids.join('_');
    final actualRoomId = widget.isGroup ? widget.receiverId : chatRoomId;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: emojis.map((emoji) {
          return InkWell(
            onTap: () {
              Navigator.pop(context);
              _chatService.addReaction(
                actualRoomId,
                message.messageId!,
                FirebaseAuth.instance.currentUser!.uid,
                emoji,
                isGroup: widget.isGroup,
              );
            },
            child: Text(emoji, style: const TextStyle(fontSize: 28)),
          );
        }).toList(),
      ),
    );
  }

  void _showMessageActions(ChatMessage message) {
    if (message.isDeleted) return;
    HapticFeedback.mediumImpact();

    final isMe = message.senderId == FirebaseAuth.instance.currentUser!.uid;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A).withOpacity(0.95),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            _buildReactionPicker(message),
            const Divider(color: Colors.white10),
            if (isMe)
              ListTile(
                leading: const Icon(Icons.edit_rounded, color: Colors.blue),
                title: const Text('Edit Message',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _onEdit(message);
                },
              ),
            ListTile(
              leading:
                  const Icon(Icons.reply_rounded, color: AppTheme.accentCyan),
              title: const Text('Reply', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                _onReply(message);
              },
            ),
            if (isMe || !widget.isGroup) // Delete for me
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: Colors.redAccent),
                title: const Text('Delete for Me',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _chatService.deleteMessage(
                    widget.receiverId,
                    FirebaseAuth.instance.currentUser!.uid,
                    message.messageId!,
                    false,
                    isGroup: widget.isGroup,
                  );
                },
              ),
            if (isMe)
              ListTile(
                leading:
                    const Icon(Icons.delete_forever_rounded, color: Colors.red),
                title: const Text('Delete for Everyone',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _chatService.deleteMessage(
                    widget.receiverId,
                    FirebaseAuth.instance.currentUser!.uid,
                    message.messageId!,
                    true,
                    isGroup: widget.isGroup,
                  );
                },
              ),
            const SizedBox(height: 20),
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
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(width: 12),
                Text(
                  'Uploading file...',
                  style: TextStyle(color: AppTheme.textPrimary, fontSize: 12),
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
                          setState(() {
                            _showEmojiPicker = !_showEmojiPicker;
                            if (_showEmojiPicker) {
                              _focusNode.unfocus();
                            } else {
                              _focusNode.requestFocus();
                            }
                          });
                        },
                        icon: Icon(
                          _showEmojiPicker
                              ? Icons.keyboard_rounded
                              : Icons.emoji_emotions_outlined,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _sendImage();
                        },
                        icon: const Icon(Icons.add_photo_alternate_rounded,
                            color: AppTheme.textPrimary),
                      ),
                      IconButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _pickAndSendFile();
                        },
                        icon: const Icon(Icons.attach_file_rounded,
                            color: AppTheme.textPrimary),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          focusNode: _focusNode,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            hintText: 'Message...',
                            hintStyle: TextStyle(color: Colors.white),
                            border: InputBorder.none,
                            contentPadding:
                                EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onTap: () {
                            if (_showEmojiPicker) {
                              setState(() {
                                _showEmojiPicker = false;
                              });
                            }
                          },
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
        if (_showEmojiPicker)
          SizedBox(
            height: 250,
            child: EmojiPicker(
              textEditingController: _messageController,
              config: const Config(
                height: 250,
                checkPlatformCompatibility: true,
              ),
            ),
          ),
      ],
    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.3);
  }
}
