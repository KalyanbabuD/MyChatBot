import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import '../models/group_model.dart';
import '../services/chat_service.dart';
import '../utils/app_theme.dart';
import '../utils/image_helper.dart';

class GroupInfoScreen extends StatefulWidget {
  final String groupId;
  const GroupInfoScreen({super.key, required this.groupId});

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final ChatService _chatService = ChatService();
  final String currentUserId = FirebaseAuth.instance.currentUser!.uid;
  bool _isUpdatingIcon = false;

  void _leaveGroup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Leave Group', style: TextStyle(color: Colors.white)),
        content: const Text('Are you sure you want to leave this group?',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white24)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave',
                style: TextStyle(color: AppTheme.accentRose)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _chatService.leaveGroup(widget.groupId);
      if (mounted) {
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    }
  }

  void _updateIcon() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);

    if (image != null) {
      setState(() => _isUpdatingIcon = true);
      try {
        await _chatService.updateGroupIcon(widget.groupId, image);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error updating icon: $e')),
          );
        }
      } finally {
        if (mounted) setState(() => _isUpdatingIcon = false);
      }
    }
  }

  void _showAddMembersSheet(List<String> existingMembers) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _AddMembersSheet(
        groupId: widget.groupId,
        existingMembers: existingMembers,
      ),
    );
  }

  void _showMemberActions(String memberId, String memberName,
      bool isMemberAdmin, bool isCurrentIdAdmin) {
    if (!isCurrentIdAdmin || memberId == currentUserId) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: Icon(
              isMemberAdmin
                  ? Icons.person_remove_rounded
                  : Icons.person_add_rounded,
              color: AppTheme.accentIndigo,
            ),
            title: Text(
              isMemberAdmin ? 'Dismiss as Admin' : 'Make Group Admin',
              style: const TextStyle(color: Colors.white),
            ),
            onTap: () {
              Navigator.pop(context);
              _chatService.toggleAdminStatus(
                  widget.groupId, memberId, !isMemberAdmin);
            },
          ),
          ListTile(
            leading: const Icon(Icons.group_remove_rounded,
                color: AppTheme.accentRose),
            title: Text(
              'Remove $memberName',
              style: const TextStyle(color: AppTheme.accentRose),
            ),
            onTap: () {
              Navigator.pop(context);
              _removeMember(memberId, memberName);
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  void _removeMember(String memberId, String memberName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title:
            const Text('Remove Member', style: TextStyle(color: Colors.white)),
        content: Text(
            'Are you sure you want to remove $memberName from the group?',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white24)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove',
                style: TextStyle(color: AppTheme.accentRose)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _chatService.removeGroupMember(widget.groupId, memberId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('groups')
            .doc(widget.groupId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final groupData = snapshot.data!.data() as Map<String, dynamic>;
          final group = GroupChat.fromMap(groupData);
          final bool isAdmin = group.admins.contains(currentUserId);

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 300,
                pinned: true,
                backgroundColor: Colors.black,
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: 'profile_${widget.groupId}',
                        child: group.groupIcon != null &&
                                group.groupIcon!.isNotEmpty
                            ? Image.network(group.groupIcon!, fit: BoxFit.cover)
                            : Container(
                                color: AppTheme.accentIndigo.withOpacity(0.1),
                                child: const Icon(Icons.groups_2_rounded,
                                    size: 100, color: Colors.white10),
                              ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withOpacity(0.8),
                            ],
                          ),
                        ),
                      ),
                      if (isAdmin)
                        Positioned(
                          bottom: 20,
                          right: 20,
                          child: FloatingActionButton.small(
                            onPressed: _updateIcon,
                            backgroundColor: AppTheme.accentIndigo,
                            child: _isUpdatingIcon
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.edit_rounded, size: 18),
                          ),
                        ),
                    ],
                  ),
                  title: Text(group.name,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${group.members.length} Members',
                            style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 16,
                                fontWeight: FontWeight.w600),
                          ),
                          if (isAdmin)
                            IconButton(
                              onPressed: () =>
                                  _showAddMembersSheet(group.members),
                              icon: const Icon(Icons.person_add_alt_1_rounded,
                                  color: AppTheme.accentCyan),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: group.members.length,
                        itemBuilder: (context, index) {
                          final memberId = group.members[index];
                          final isMemberAdmin = group.admins.contains(memberId);

                          return StreamBuilder<DocumentSnapshot>(
                            stream: FirebaseFirestore.instance
                                .collection('users')
                                .doc(memberId)
                                .snapshots(),
                            builder: (context, userSnap) {
                              if (!userSnap.hasData) return const SizedBox();
                              final userData = userSnap.data!.data()
                                  as Map<String, dynamic>?;
                              final name = userData?['displayName'] ?? 'User';
                              final photoUrl = userData?['photoUrl'];

                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: AppTheme.glassCard(
                                  borderRadius: BorderRadius.circular(16),
                                  opacity: 0.05,
                                  child: ListTile(
                                    leading: Hero(
                                      tag: 'profile_$memberId',
                                      child: CircleAvatar(
                                        backgroundImage:
                                            getProfileImage(photoUrl),
                                        child: photoUrl == null
                                            ? const Icon(Icons.person,
                                                color: Colors.white10)
                                            : null,
                                      ),
                                    ),
                                    title: Text(name,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w500)),
                                    trailing: isMemberAdmin
                                        ? Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: AppTheme.accentIndigo
                                                  .withOpacity(0.1),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                  color: AppTheme.accentIndigo
                                                      .withOpacity(0.3)),
                                            ),
                                            child: GestureDetector(
                                              onTap: () => _showMemberActions(
                                                  memberId,
                                                  name,
                                                  isMemberAdmin,
                                                  isAdmin),
                                              child: const Text('Admin',
                                                  style: TextStyle(
                                                      color:
                                                          AppTheme.accentIndigo,
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.bold)),
                                            ),
                                          )
                                        : (isAdmin && memberId != currentUserId)
                                            ? IconButton(
                                                icon: const Icon(
                                                    Icons.more_vert_rounded,
                                                    color: Colors.white24),
                                                onPressed: () =>
                                                    _showMemberActions(
                                                        memberId,
                                                        name,
                                                        isMemberAdmin,
                                                        isAdmin),
                                              )
                                            : null,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 40),
                      Center(
                        child: TextButton.icon(
                          onPressed: _leaveGroup,
                          icon: const Icon(Icons.logout_rounded,
                              color: AppTheme.accentRose),
                          label: const Text('Leave Group',
                              style: TextStyle(
                                  color: AppTheme.accentRose,
                                  fontWeight: FontWeight.bold)),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 30, vertical: 15),
                            backgroundColor:
                                AppTheme.accentRose.withOpacity(0.1),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 100),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AddMembersSheet extends StatefulWidget {
  final String groupId;
  final List<String> existingMembers;

  const _AddMembersSheet({
    required this.groupId,
    required this.existingMembers,
  });

  @override
  State<_AddMembersSheet> createState() => _AddMembersSheetState();
}

class _AddMembersSheetState extends State<_AddMembersSheet> {
  final ChatService _chatService = ChatService();
  final List<String> _selectedUserIds = [];
  bool _isLoading = false;

  void _toggleUser(String userId) {
    setState(() {
      if (_selectedUserIds.contains(userId)) {
        _selectedUserIds.remove(userId);
      } else {
        _selectedUserIds.add(userId);
      }
    });
  }

  void _addMembers() async {
    if (_selectedUserIds.isEmpty) return;

    setState(() => _isLoading = true);
    try {
      await _chatService.addGroupMembers(widget.groupId, _selectedUserIds);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error adding members: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: const BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          AppTheme.meshBackground(),
          Column(
            children: [
              const SizedBox(height: 20),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'Add New Members',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: _chatService.getUsersStream(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final users = snapshot.data!.docs
                        .where(
                            (doc) => !widget.existingMembers.contains(doc.id))
                        .toList();

                    if (users.isEmpty) {
                      return const Center(
                        child: Text('All contacts are already members',
                            style: TextStyle(color: Colors.white38)),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      itemCount: users.length,
                      itemBuilder: (context, index) {
                        final userData =
                            users[index].data() as Map<String, dynamic>;
                        final userId = users[index].id;
                        final isSelected = _selectedUserIds.contains(userId);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GestureDetector(
                            onTap: () => _toggleUser(userId),
                            child: AppTheme.glassCard(
                              borderRadius: BorderRadius.circular(20),
                              opacity: isSelected ? 0.15 : 0.05,
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundImage:
                                      getProfileImage(userData['photoUrl']),
                                ),
                                title: Text(userData['displayName'] ?? 'User',
                                    style:
                                        const TextStyle(color: Colors.white)),
                                trailing: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected
                                          ? AppTheme.accentIndigo
                                          : Colors.white24,
                                      width: 2,
                                    ),
                                    color: isSelected
                                        ? AppTheme.accentIndigo
                                        : null,
                                  ),
                                  child: isSelected
                                      ? const Icon(Icons.check,
                                          color: Colors.white, size: 16)
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
                child: SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _selectedUserIds.isEmpty || _isLoading
                        ? null
                        : _addMembers,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentIndigo,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                    ),
                    child: _isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text('ADD SELECTED',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
