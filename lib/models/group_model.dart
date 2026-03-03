import 'package:cloud_firestore/cloud_firestore.dart';

class GroupChat {
  final String groupId;
  final String name;
  final String? groupIcon;
  final List<String> members; // List of user IDs
  final List<String> admins; // List of admin user IDs
  final String lastMessage;
  final String lastMessageSender;
  final Timestamp lastMessageTime;
  final bool isGroup;

  GroupChat({
    required this.groupId,
    required this.name,
    this.groupIcon,
    required this.members,
    required this.admins,
    this.lastMessage = "",
    this.lastMessageSender = "",
    required this.lastMessageTime,
    this.isGroup = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'groupId': groupId,
      'name': name,
      'groupIcon': groupIcon,
      'members': members,
      'admins': admins,
      'lastMessage': lastMessage,
      'lastMessageSender': lastMessageSender,
      'lastMessageTime': lastMessageTime,
      'isGroup': isGroup,
    };
  }

  factory GroupChat.fromMap(Map<String, dynamic> map) {
    return GroupChat(
      groupId: map['groupId'] ?? '',
      name: map['name'] ?? '',
      groupIcon: map['groupIcon'],
      members: List<String>.from(map['members'] ?? []),
      admins: List<String>.from(map['admins'] ?? []),
      lastMessage: map['lastMessage'] ?? '',
      lastMessageSender: map['lastMessageSender'] ?? '',
      lastMessageTime: map['lastMessageTime'] ?? Timestamp.now(),
      isGroup: map['isGroup'] ?? true,
    );
  }
}
