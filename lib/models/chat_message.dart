import 'package:cloud_firestore/cloud_firestore.dart';

enum MessageType { text, image, file }

class ChatMessage {
  final String? messageId;
  final String senderId;
  final String text;
  final Timestamp timestamp;
  final bool isUser;
  final MessageType type;
  final bool isRead;

  ChatMessage({
    this.messageId,
    required this.senderId,
    required this.text,
    required this.timestamp,
    this.isUser = true,
    this.type = MessageType.text,
    this.isRead = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'senderId': senderId,
      'text': text,
      'timestamp': timestamp,
      'isUser': isUser,
      'type': type.toString().split('.').last,
      'isRead': isRead,
    };
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map, {String? id}) {
    return ChatMessage(
      messageId: id,
      senderId: map['senderId'] ?? '',
      text: map['text'] ?? '',
      timestamp: map['timestamp'] ?? Timestamp.now(),
      isUser: map['isUser'] ?? true,
      isRead: map['isRead'] ?? false,
      type: MessageType.values.firstWhere(
        (e) => e.name == (map['type'] ?? 'text'),
        orElse: () => MessageType.text,
      ),
    );
  }
}
