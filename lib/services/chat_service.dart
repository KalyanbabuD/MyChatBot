import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../models/chat_message.dart';
import 'encryption_service.dart';

class ChatService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Send message
  Future<void> sendMessage(
      String receiverId, String senderId, String text) async {
    final List<String> ids = [senderId, receiverId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    // Encrypt the message text before sending (unless it's an image URL, though we can still encrypt URLs)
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
          ).toMap(),
        );
  }

  // Send image message
  Future<void> sendImage(
      String receiverId, String senderId, XFile imageFile) async {
    final List<String> ids = [senderId, receiverId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    // Upload to Firebase Storage
    final String fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref = FirebaseStorage.instance
        .ref()
        .child('chat_images')
        .child(chatRoomId)
        .child(fileName);

    final bytes = await imageFile.readAsBytes();
    await ref.putData(
      bytes,
      SettableMetadata(contentType: 'image/jpeg'),
    );
    final String imageUrl = await ref.getDownloadURL();

    // The image URL is also encrypted for consistency
    final String encryptedUrl = EncryptionService.encryptText(imageUrl);

    await _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .add(
          ChatMessage(
            senderId: senderId,
            text: encryptedUrl,
            timestamp: Timestamp.now(),
            type: MessageType.image,
          ).toMap(),
        );
  }

  // Get messages stream
  Stream<QuerySnapshot> getMessages(String userId, String otherUserId) {
    final List<String> ids = [userId, otherUserId];
    ids.sort();
    final String chatRoomId = ids.join('_');

    return _db
        .collection('chat_rooms')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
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
      return ChatMessage.fromMap(
          snapshot.docs.first.data() as Map<String, dynamic>);
    });
  }

  // Get list of users (to start a chat)
  Stream<QuerySnapshot> getUsersStream() {
    return _db.collection('users').snapshots();
  }
}
