import 'package:cloud_firestore/cloud_firestore.dart';

enum MessageType { text, image, file, locationRequest }

class ChatMessage {
  final String? messageId;
  final String senderId;
  final String text;
  final Timestamp timestamp;
  final bool isUser;
  final MessageType type;
  final bool isRead;
  final Timestamp? deliveredAt;
  final bool isDeleted;
  final bool deletedForEveryone;
  final String? replyToId;
  final String? replyToText;
  final String? fileName;
  final String? senderName;
  final bool isViewOnce;
  final bool isViewed;
  final Map<String, String>? reactions;
  final bool isEdited;

  ChatMessage({
    this.messageId,
    required this.senderId,
    required this.text,
    required this.timestamp,
    this.isUser = true,
    this.type = MessageType.text,
    this.isRead = false,
    this.deliveredAt,
    this.isDeleted = false,
    this.deletedForEveryone = false,
    this.replyToId,
    this.replyToText,
    this.fileName,
    this.senderName,
    this.isViewOnce = false,
    this.isViewed = false,
    this.reactions,
    this.isEdited = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'senderId': senderId,
      'text': text,
      'timestamp': timestamp,
      'isUser': isUser,
      'type': type.toString().split('.').last,
      'isRead': isRead,
      'deliveredAt': deliveredAt,
      'isDeleted': isDeleted,
      'deletedForEveryone': deletedForEveryone,
      'replyToId': replyToId,
      'replyToText': replyToText,
      'fileName': fileName,
      'senderName': senderName,
      'isViewOnce': isViewOnce,
      'isViewed': isViewed,
      'reactions': reactions,
      'isEdited': isEdited,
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
      deliveredAt: map['deliveredAt'],
      isDeleted: map['isDeleted'] ?? false,
      deletedForEveryone: map['deletedForEveryone'] ?? false,
      replyToId: map['replyToId'],
      replyToText: map['replyToText'],
      fileName: map['fileName'],
      senderName: map['senderName'],
      isViewOnce: map['isViewOnce'] ?? false,
      isViewed: map['isViewed'] ?? false,
      reactions: map['reactions'] != null
          ? Map<String, String>.from(map['reactions'])
          : null,
      isEdited: map['isEdited'] ?? false,
      type: MessageType.values.firstWhere(
        (e) => e.name == (map['type'] ?? 'text'),
        orElse: () => MessageType.text,
      ),
    );
  }
}
