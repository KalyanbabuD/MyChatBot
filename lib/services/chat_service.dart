import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../models/chat_message.dart';
import '../models/group_model.dart';
import 'encryption_service.dart';

class ChatService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  // --- Group Chat Methods ---

  Future<void> createGroup(String name, List<String> memberIds) async {
    final creatorId = FirebaseAuth.instance.currentUser!.uid;
    if (!memberIds.contains(creatorId)) {
      memberIds.add(creatorId);
    }

    final groupRef = _db.collection('groups').doc();
    final group = GroupChat(
      groupId: groupRef.id,
      name: name,
      members: memberIds,
      admins: [creatorId],
      lastMessageTime: Timestamp.now(),
    );

    await groupRef.set(group.toMap());
  }

  /// Delete a group (admin only). Deletes all messages + the group doc.
  Future<void> deleteGroup(String groupId) async {
    // Delete all messages in the group
    final messagesSnapshot = await _db
        .collection('groups')
        .doc(groupId)
        .collection('messages')
        .get();

    final batch = _db.batch();
    for (final doc in messagesSnapshot.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();

    // Delete the group document
    await _db.collection('groups').doc(groupId).delete();

    debugPrint(
        '[CHAT] 🗑️ Group $groupId deleted with ${messagesSnapshot.docs.length} messages');
  }

  /// Delete a P2P chat room and all its messages
  Future<void> deleteChat(String otherUserId) async {
    final currentUserId = FirebaseAuth.instance.currentUser!.uid;
    final ids = [currentUserId, otherUserId];
    ids.sort();
    final chatRoomId = ids.join('_');

    // Delete all messages
    final messagesSnapshot = await _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .get();

    final batch = _db.batch();
    for (final doc in messagesSnapshot.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();

    // Delete the chat room doc
    await _db.collection('chat_rooms').doc(chatRoomId).delete();

    debugPrint(
        '[CHAT] Deleted P2P chat $chatRoomId (${messagesSnapshot.docs.length} messages)');
  }

  Stream<List<GroupChat>> getGroupsStream() {
    final userId = FirebaseAuth.instance.currentUser!.uid;
    return _db
        .collection('groups')
        .where('members', arrayContains: userId)
        .orderBy('lastMessageTime', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => GroupChat.fromMap(doc.data())).toList();
    });
  }

  Future<void> sendGroupMessage(
      String groupId, String senderId, String text) async {
    final String encryptedText = EncryptionService.encryptText(text);

    final messageData = ChatMessage(
      senderId: senderId,
      text: encryptedText,
      timestamp: Timestamp.now(),
      type: MessageType.text,
    ).toMap();

    // Add message to group's messages subcollection
    await _db
        .collection('groups')
        .doc(groupId)
        .collection('messages')
        .add(messageData);

    // Update group's last message info for list view
    await _db.collection('groups').doc(groupId).update({
      'lastMessage': encryptedText,
      'lastMessageSender': senderId,
      'lastMessageTime': Timestamp.now(),
    });
  }

  Stream<QuerySnapshot> getGroupMessages(String groupId, {int limit = 20}) {
    return _db
        .collection('groups')
        .doc(groupId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots();
  }

  Future<void> leaveGroup(String groupId) async {
    final userId = FirebaseAuth.instance.currentUser!.uid;
    final groupDoc = await _db.collection('groups').doc(groupId).get();
    if (!groupDoc.exists) return;

    final data = groupDoc.data()!;
    final members = List<String>.from(data['members'] ?? []);
    final admins = List<String>.from(data['admins'] ?? []);

    // Remove user from members and admins
    members.remove(userId);
    admins.remove(userId);

    // If no members left, delete the group
    if (members.isEmpty) {
      await deleteGroup(groupId);
      return;
    }

    // If user was the last admin, promote the first remaining member
    if (admins.isEmpty && members.isNotEmpty) {
      admins.add(members.first);
      debugPrint('[CHAT] Admin left → auto-promoted ${members.first} to admin');
    }

    await _db.collection('groups').doc(groupId).update({
      'members': members,
      'admins': admins,
    });
  }

  Future<void> updateGroupIcon(String groupId, XFile imageFile) async {
    final fileName = 'group_icon_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref =
        _storage.ref().child('group_icons').child(groupId).child(fileName);

    try {
      final bytes = await imageFile.readAsBytes();
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      final iconUrl = await ref.getDownloadURL();
      await _db
          .collection('groups')
          .doc(groupId)
          .update({'groupIcon': iconUrl});
    } catch (e) {
      debugPrint("Update Group Icon Error: $e");
      rethrow;
    }
  }

  Future<void> addGroupMembers(String groupId, List<String> memberIds) async {
    await _db.collection('groups').doc(groupId).update({
      'members': FieldValue.arrayUnion(memberIds),
    });
  }

  Future<void> removeGroupMember(String groupId, String memberId) async {
    await _db.collection('groups').doc(groupId).update({
      'members': FieldValue.arrayRemove([memberId]),
      'admins': FieldValue.arrayRemove([memberId]),
    });
  }

  Future<void> toggleAdminStatus(
      String groupId, String memberId, bool makeAdmin) async {
    if (makeAdmin) {
      await _db.collection('groups').doc(groupId).update({
        'admins': FieldValue.arrayUnion([memberId]),
      });
    } else {
      await _db.collection('groups').doc(groupId).update({
        'admins': FieldValue.arrayRemove([memberId]),
      });
    }
  }

  // --- Typing Indicators ---

  Future<void> setTypingStatus(String targetId, bool isTyping,
      {bool isGroup = false}) async {
    final userId = FirebaseAuth.instance.currentUser!.uid;
    final DocumentReference docRef;

    if (isGroup) {
      docRef = _db.collection('groups').doc(targetId);
    } else {
      final List<String> ids = [userId, targetId];
      ids.sort();
      final chatRoomId = ids.join('_');
      docRef = _db.collection('chat_rooms').doc(chatRoomId);
    }

    if (isTyping) {
      await docRef.update({
        'typingUsers': FieldValue.arrayUnion([userId]),
      });
    } else {
      await docRef.update({
        'typingUsers': FieldValue.arrayRemove([userId]),
      });
    }
  }

  Stream<List<String>> getTypingStream(String targetId,
      {bool isGroup = false}) {
    final userId = FirebaseAuth.instance.currentUser!.uid;
    final DocumentReference docRef;

    if (isGroup) {
      docRef = _db.collection('groups').doc(targetId);
    } else {
      final List<String> ids = [userId, targetId];
      ids.sort();
      final chatRoomId = ids.join('_');
      docRef = _db.collection('chat_rooms').doc(chatRoomId);
    }

    return docRef.snapshots().map((snapshot) {
      if (!snapshot.exists) return [];
      final data = snapshot.data() as Map<String, dynamic>;
      final List<dynamic> typingUsers = data['typingUsers'] ?? [];
      return typingUsers.where((uid) => uid != userId).cast<String>().toList();
    });
  }

  // --- Individual Chat Methods ---

  // Send message
  Future<void> sendMessage(String receiverId, String senderId, String text,
      {String? replyToId, String? replyToText}) async {
    final List<String> ids = [senderId, receiverId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    // Encrypt the message text before sending
    final String encryptedText = EncryptionService.encryptText(text);

    await _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .add(
          ChatMessage(
            senderId: senderId,
            text: encryptedText,
            timestamp: Timestamp.now(),
            type: MessageType.text,
            replyToId: replyToId,
            replyToText: replyToText,
          ).toMap(),
        );
  }

  /// Send a location request message in chat
  Future<void> sendLocationRequestMessage(
      String receiverId, String senderId, String sessionId) async {
    final List<String> ids = [senderId, receiverId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    await _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .add(
          ChatMessage(
            senderId: senderId,
            text: sessionId, // Store session ID as text (not encrypted)
            timestamp: Timestamp.now(),
            type: MessageType.locationRequest,
          ).toMap(),
        );
  }

  // Delete message
  Future<void> deleteMessage(
      String receiverId, String senderId, String messageId, bool forEveryone,
      {bool isGroup = false}) async {
    final DocumentReference docRef;

    if (isGroup) {
      docRef = _db
          .collection('groups')
          .doc(receiverId)
          .collection('messages')
          .doc(messageId);
    } else {
      final List<String> ids = [senderId, receiverId];
      ids.sort();
      final String chatRoomId = ids.join('_');
      docRef = _db
          .collection('chat_rooms')
          .doc(chatRoomId)
          .collection('messages')
          .doc(messageId);
    }

    if (forEveryone) {
      await docRef.update({
        'text': EncryptionService.encryptText('This message was deleted'),
        'isDeleted': true,
        'deletedForEveryone': true,
      });
    } else {
      await docRef.update({
        'isDeleted': true,
      });
    }
  }

  // Update message
  Future<void> updateMessage(
      String receiverId, String senderId, String messageId, String newText,
      {bool isGroup = false}) async {
    final DocumentReference docRef;

    if (isGroup) {
      docRef = _db
          .collection('groups')
          .doc(receiverId)
          .collection('messages')
          .doc(messageId);
    } else {
      final List<String> ids = [senderId, receiverId];
      ids.sort();
      final String chatRoomId = ids.join('_');
      docRef = _db
          .collection('chat_rooms')
          .doc(chatRoomId)
          .collection('messages')
          .doc(messageId);
    }

    await docRef.update({
      'text': EncryptionService.encryptText(newText),
      'isEdited': true,
      'timestamp': Timestamp.now(),
    });
  }

  // Send image message with group support
  Future<void> sendImage(String receiverId, String senderId, XFile imageFile,
      {bool isGroup = false, bool isViewOnce = false}) async {
    final String storagePath;
    if (isGroup) {
      storagePath = 'group_images/$receiverId';
    } else {
      final List<String> ids = [senderId, receiverId];
      ids.sort();
      storagePath = 'chat_images/${ids.join('_')}';
    }

    final String fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref = _storage.ref().child(storagePath).child(fileName);

    try {
      debugPrint("Uploading image to: ${ref.fullPath}");
      await ref.putFile(
        File(imageFile.path),
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final String imageUrl = await ref.getDownloadURL();
      final String encryptedUrl = EncryptionService.encryptText(imageUrl);

      final messageData = ChatMessage(
        senderId: senderId,
        text: encryptedUrl,
        timestamp: Timestamp.now(),
        type: MessageType.image,
        isViewOnce: isViewOnce,
      ).toMap();

      if (isGroup) {
        await _db
            .collection('groups')
            .doc(receiverId)
            .collection('messages')
            .add(messageData);
        await _db.collection('groups').doc(receiverId).update({
          'lastMessage': encryptedUrl,
          'lastMessageSender': senderId,
          'lastMessageTime': Timestamp.now(),
        });
      } else {
        final List<String> ids = [senderId, receiverId];
        ids.sort();
        final String chatRoomId = ids.join('_');
        await _db
            .collection('chat_rooms')
            .doc(chatRoomId)
            .collection('messages')
            .add(messageData);
      }
    } catch (e) {
      debugPrint("Firebase Storage Error (sendImage): $e");
      rethrow;
    }
  }

  // Send generic file with group support
  Future<void> sendFile(
      String receiverId, String senderId, String filePath, String fileName,
      {bool isGroup = false}) async {
    final String storagePath;
    if (isGroup) {
      storagePath = 'group_files/$receiverId';
    } else {
      final List<String> ids = [senderId, receiverId];
      ids.sort();
      storagePath = 'chat_files/${ids.join('_')}';
    }

    final ref = _storage.ref().child(storagePath).child(fileName);

    try {
      debugPrint("Uploading file to: ${ref.fullPath}");
      await ref.putFile(
        File(filePath),
        SettableMetadata(
          customMetadata: {'fileName': fileName},
        ),
      );

      final String fileUrl = await ref.getDownloadURL();
      debugPrint("File uploaded successfully: $fileUrl");
      final String encryptedUrl = EncryptionService.encryptText(fileUrl);

      final messageData = ChatMessage(
        senderId: senderId,
        text: encryptedUrl,
        timestamp: Timestamp.now(),
        type: MessageType.file,
        fileName: fileName,
      ).toMap();

      if (isGroup) {
        await _db
            .collection('groups')
            .doc(receiverId)
            .collection('messages')
            .add(messageData);
        await _db.collection('groups').doc(receiverId).update({
          'lastMessage': encryptedUrl,
          'lastMessageSender': senderId,
          'lastMessageTime': Timestamp.now(),
        });
      } else {
        final List<String> ids = [senderId, receiverId];
        ids.sort();
        final String chatRoomId = ids.join('_');
        await _db
            .collection('chat_rooms')
            .doc(chatRoomId)
            .collection('messages')
            .add(messageData);
      }
    } catch (e) {
      debugPrint("Firebase Storage Error (sendFile): $e");
      rethrow;
    }
  }

  // Get messages stream with pagination
  Stream<QuerySnapshot> getMessages(String userId, String otherUserId,
      {int limit = 20}) {
    final List<String> ids = [userId, otherUserId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    return _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots();
  }

  // Mark messages as read
  Future<void> markMessagesAsRead(String userId, String otherUserId) async {
    final List<String> ids = [userId, otherUserId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    final unreadMessages = await _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .where('senderId', isEqualTo: otherUserId)
        .where('isRead', isEqualTo: false)
        .get();

    for (var doc in unreadMessages.docs) {
      await doc.reference.update({'isRead': true});
    }
  }

  // Mark messages as delivered
  Future<void> markMessagesAsDelivered(
      String userId, String otherUserId) async {
    final List<String> ids = [userId, otherUserId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    final undeliveredMessages = await _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .where('senderId', isEqualTo: otherUserId)
        .where('deliveredAt', isNull: true)
        .get();

    for (var doc in undeliveredMessages.docs) {
      await doc.reference.update({'deliveredAt': Timestamp.now()});
    }
  }

  // Get unread message count stream
  Stream<int> getUnreadCountStream(String otherUserId) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return Stream.value(0);

    final List<String> ids = [currentUser.uid, otherUserId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    return _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .where('senderId', isEqualTo: otherUserId)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }

  // Get last message stream
  Stream<ChatMessage?> getLastMessageStream(String otherUserId) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return Stream.value(null);

    final List<String> ids = [currentUser.uid, otherUserId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    return _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .limit(1)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isEmpty) return null;
      return ChatMessage.fromMap(snapshot.docs.first.data());
    });
  }

  // Get list of users (to start a chat)
  Stream<QuerySnapshot> getUsersStream() {
    return _db.collection('users').snapshots();
  }

  // Mark view-once message as viewed
  Future<void> markMessageAsViewed(String chatRoomId, String messageId,
      {bool isGroup = false}) async {
    final collection = isGroup ? 'groups' : 'chat_rooms';
    await _db
        .collection(collection)
        .doc(chatRoomId)
        .collection('messages')
        .doc(messageId)
        .update({'isViewed': true});
  }

  // Add emoji reaction to a message
  Future<void> addReaction(
      String chatRoomId, String messageId, String senderId, String emoji,
      {bool isGroup = false}) async {
    final collection = isGroup ? 'groups' : 'chat_rooms';
    await _db
        .collection(collection)
        .doc(chatRoomId)
        .collection('messages')
        .doc(messageId)
        .set({
      'reactions': {senderId: emoji}
    }, SetOptions(merge: true));
  }

  // --- Wallpaper Methods ---

  Future<String> uploadWallpaper(
      String targetId, String userId, String filePath,
      {bool isGroup = false}) async {
    final String chatRoomId;
    if (isGroup) {
      chatRoomId = targetId;
    } else {
      final ids = [userId, targetId];
      ids.sort();
      chatRoomId = ids.join('_');
    }

    final ref =
        _storage.ref().child('wallpapers').child(chatRoomId).child('bg.jpg');
    await ref.putFile(File(filePath));
    final url = await ref.getDownloadURL();

    final DocumentReference docRef = isGroup
        ? _db.collection('groups').doc(targetId)
        : _db.collection('chat_rooms').doc(chatRoomId);

    await docRef.set({'wallpaperUrl': url}, SetOptions(merge: true));
    return url;
  }

  Future<String?> getWallpaper(String targetId, String userId,
      {bool isGroup = false}) async {
    final String chatRoomId;
    if (isGroup) {
      chatRoomId = targetId;
    } else {
      final ids = [userId, targetId];
      ids.sort();
      chatRoomId = ids.join('_');
    }

    final DocumentReference docRef = isGroup
        ? _db.collection('groups').doc(targetId)
        : _db.collection('chat_rooms').doc(chatRoomId);

    final doc = await docRef.get();
    if (doc.exists) {
      final data = doc.data() as Map<String, dynamic>;
      return data['wallpaperUrl'];
    }
    return null;
  }

  Future<void> removeWallpaper(String targetId, String userId,
      {bool isGroup = false}) async {
    final String chatRoomId;
    if (isGroup) {
      chatRoomId = targetId;
    } else {
      final ids = [userId, targetId];
      ids.sort();
      chatRoomId = ids.join('_');
    }

    final DocumentReference docRef = isGroup
        ? _db.collection('groups').doc(targetId)
        : _db.collection('chat_rooms').doc(chatRoomId);

    try {
      await docRef.update({'wallpaperUrl': FieldValue.delete()});
    } catch (e) {
      // Doc might not exist
    }

    try {
      final ref =
          _storage.ref().child('wallpapers').child(chatRoomId).child('bg.jpg');
      await ref.delete();
    } catch (e) {
      // File might not exist
    }
  }
}
