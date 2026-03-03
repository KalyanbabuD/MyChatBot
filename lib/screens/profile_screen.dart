import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:ui' as ui;

import '../services/auth_service.dart';
import '../models/app_user.dart';
import '../utils/image_helper.dart';
import '../utils/app_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  final ImagePicker _picker = ImagePicker();

  AppUser? _userData;
  bool _isLoading = true;
  bool _isEditingName = false;
  bool _isEditingAbout = false;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _aboutController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final data = await _authService.getUserDetails(user.uid);
      if (mounted) {
        setState(() {
          _userData = data;
          _nameController.text = data?.displayName ?? '';
          _aboutController.text =
              data?.about ?? 'Stay connected with Trending Chat.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 90,
      );

      if (pickedFile != null) {
        final croppedFile = await _cropImage(pickedFile.path);

        if (croppedFile != null) {
          setState(() => _isLoading = true);

          Uint8List? bytes;
          if (kIsWeb) {
            bytes = await croppedFile.readAsBytes();
          } else {
            bytes = await _compressImage(croppedFile.path);
          }

          if (bytes != null) {
            final base64String = base64Encode(bytes);
            await _authService.updateUserProfile(photoUrl: base64String);
            await _loadUserData();
          }
        }
      }
    } catch (e) {
      debugPrint("Error picking/cropping image: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error picking image: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<CroppedFile?> _cropImage(String path) async {
    return await ImageCropper().cropImage(
      sourcePath: path,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop Image',
          toolbarColor: Colors.black,
          toolbarWidgetColor: Colors.white,
          initAspectRatio: CropAspectRatioPreset.square,
          lockAspectRatio: true,
          activeControlsWidgetColor: AppTheme.accentIndigo,
          backgroundColor: Colors.black,
        ),
        IOSUiSettings(
          title: 'Crop Image',
          aspectRatioLockEnabled: true,
        ),
        WebUiSettings(
          context: context,
          presentStyle: WebPresentStyle.dialog,
          size: const CropperSize(width: 300, height: 300),
        ),
      ],
    );
  }

  Future<Uint8List?> _compressImage(String path) async {
    if (kIsWeb) return null;
    return await FlutterImageCompress.compressWithFile(
      path,
      quality: 85,
      minWidth: 800,
      minHeight: 800,
    );
  }

  Future<void> _deleteImage() async {
    setState(() => _isLoading = true);
    await _authService.updateUserProfile(photoUrl: '');
    await _loadUserData();
    if (mounted) setState(() => _isLoading = false);
  }

  void _showImageSourceActionSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: AppTheme.glassDecoration(
            opacity: 0.15,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(30))),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: SafeArea(
            child: Wrap(
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 8, bottom: 16),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                _buildSheetItem(
                  icon: Icons.photo_library_rounded,
                  label: 'Choose from Gallery',
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.gallery);
                  },
                ),
                _buildSheetItem(
                  icon: Icons.camera_alt_rounded,
                  label: 'Take a Photo',
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.camera);
                  },
                ),
                if (_userData?.photoUrl?.isNotEmpty ?? false)
                  _buildSheetItem(
                    icon: Icons.delete_outline_rounded,
                    label: 'Remove Current Photo',
                    isDestructive: true,
                    onTap: () {
                      Navigator.pop(context);
                      _deleteImage();
                    },
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSheetItem(
      {required IconData icon,
      required String label,
      required VoidCallback onTap,
      bool isDestructive = false}) {
    return ListTile(
      leading: Icon(icon,
          color: isDestructive ? Colors.redAccent : AppTheme.accentIndigo),
      title: Text(label,
          style: TextStyle(
              color: isDestructive ? Colors.redAccent : Colors.white,
              fontWeight: FontWeight.w500)),
      onTap: onTap,
    );
  }

  Future<void> _saveName() async {
    if (_nameController.text.trim().isNotEmpty) {
      setState(() => _isLoading = true);
      await _authService.updateUserProfile(
          displayName: _nameController.text.trim());
      await _loadUserData();
      setState(() {
        _isEditingName = false;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveAbout() async {
    setState(() => _isLoading = true);
    await _authService.updateUserProfile(about: _aboutController.text.trim());
    await _loadUserData();
    setState(() {
      _isEditingAbout = false;
      _isLoading = false;
    });
  }

  void _showFullScreenImage(ImageProvider image,
      {String title = 'Profile picture', String heroTag = 'profile_hero'}) {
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

  @override
  Widget build(BuildContext context) {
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
              title: const Text('My Profile',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
              iconTheme: const IconThemeData(color: Colors.white),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          AppTheme.meshBackground(),
          _isLoading && _userData == null
              ? const Center(
                  child:
                      CircularProgressIndicator(color: AppTheme.accentIndigo))
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 120, 24, 24),
                  child: Column(
                    children: [
                      // Profile Image Section
                      Center(
                        child: Stack(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow:
                                    AppTheme.neonGlow(AppTheme.accentIndigo),
                              ),
                              child: GestureDetector(
                                onTap: () {
                                  final image =
                                      getProfileImage(_userData?.photoUrl);
                                  if (image != null) {
                                    HapticFeedback.lightImpact();
                                    _showFullScreenImage(
                                      image,
                                      title: _userData?.displayName ??
                                          'Profile Picture',
                                      heroTag: 'profile_hero',
                                    );
                                  }
                                },
                                child: Hero(
                                  tag: 'profile_hero',
                                  child: CircleAvatar(
                                    radius: 80,
                                    backgroundColor: AppTheme.surface,
                                    backgroundImage:
                                        getProfileImage(_userData?.photoUrl),
                                    child: _userData?.photoUrl == null ||
                                            _userData!.photoUrl!.isEmpty
                                        ? const Icon(Icons.person,
                                            size: 80, color: Colors.white10)
                                        : null,
                                  ),
                                ),
                              ),
                            ).animate().scale(
                                duration: 800.ms, curve: Curves.easeOutBack),
                            Positioned(
                              bottom: 5,
                              right: 5,
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  _showImageSourceActionSheet();
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [
                                      AppTheme.accentIndigo,
                                      AppTheme.accentCyan
                                    ]),
                                    shape: BoxShape.circle,
                                    boxShadow: AppTheme.neonGlow(
                                        AppTheme.accentIndigo),
                                  ),
                                  child: const Icon(Icons.camera_alt_rounded,
                                      color: Colors.white, size: 22),
                                ),
                              ),
                            ).animate().fadeIn(delay: 400.ms).scale(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 54),

                      // Profile Info List
                      _buildModernItem(
                        icon: Icons.person_outline_rounded,
                        label: 'DISPLAY NAME',
                        value: _userData?.displayName ?? '',
                        controller: _nameController,
                        isEditing: _isEditingName,
                        onEdit: () {
                          HapticFeedback.lightImpact();
                          setState(() => _isEditingName = true);
                        },
                        onSave: () {
                          HapticFeedback.mediumImpact();
                          _saveName();
                        },
                        onCancel: () {
                          HapticFeedback.lightImpact();
                          _nameController.text = _userData?.displayName ?? '';
                          setState(() => _isEditingName = false);
                        },
                      ).animate().fadeIn(delay: 500.ms).slideY(begin: 0.1),

                      const SizedBox(height: 20),

                      _buildModernItem(
                        icon: Icons.info_outline_rounded,
                        label: 'ABOUT',
                        value: _userData?.about ??
                            'Stay connected with Trending Chat.',
                        controller: _aboutController,
                        isEditing: _isEditingAbout,
                        onEdit: () {
                          HapticFeedback.lightImpact();
                          setState(() => _isEditingAbout = true);
                        },
                        onSave: () {
                          HapticFeedback.mediumImpact();
                          _saveAbout();
                        },
                        onCancel: () {
                          HapticFeedback.lightImpact();
                          _aboutController.text = _userData?.about ??
                              'Stay connected with Trending Chat.';
                          setState(() => _isEditingAbout = false);
                        },
                      ).animate().fadeIn(delay: 600.ms).slideY(begin: 0.1),

                      const SizedBox(height: 20),

                      _buildModernItem(
                        icon: Icons.alternate_email_rounded,
                        label: 'EMAIL ADDRESS',
                        value: _userData?.email ?? '',
                        isReadOnly: true,
                      ).animate().fadeIn(delay: 700.ms).slideY(begin: 0.1),

                      const SizedBox(height: 40),

                      // Logout Button
                      SizedBox(
                        width: double.infinity,
                        height: 60,
                        child: OutlinedButton(
                          onPressed: () {
                            HapticFeedback.heavyImpact();
                            _authService.signOut();
                            Navigator.pop(context);
                          },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                                color: Colors.redAccent.withOpacity(0.3)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20)),
                          ),
                          child: const Text('LOG OUT',
                              style: TextStyle(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2)),
                        ),
                      ).animate().fadeIn(delay: 800.ms),
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildModernItem({
    required IconData icon,
    required String label,
    required String value,
    TextEditingController? controller,
    bool isEditing = false,
    bool isReadOnly = false,
    VoidCallback? onEdit,
    VoidCallback? onSave,
    VoidCallback? onCancel,
  }) {
    return AppTheme.glassCard(
      borderRadius: BorderRadius.circular(28),
      opacity: 0.08,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon,
                    color: AppTheme.accentIndigo.withOpacity(0.8), size: 16),
                const SizedBox(width: 12),
                Text(label,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.3),
                        fontSize: 11,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w900)),
                const Spacer(),
                if (!isReadOnly && !isEditing)
                  IconButton(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_rounded,
                        color: AppTheme.accentCyan, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (isEditing)
              Column(
                children: [
                  TextField(
                    controller: controller,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    autofocus: true,
                    decoration: InputDecoration(
                      enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                              color: AppTheme.accentIndigo.withOpacity(0.3))),
                      focusedBorder: const UnderlineInputBorder(
                          borderSide: BorderSide(color: AppTheme.accentIndigo)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                          onPressed: onCancel,
                          child: const Text('CANCEL',
                              style: TextStyle(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.w900))),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [
                            AppTheme.accentIndigo,
                            AppTheme.accentCyan
                          ]),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: AppTheme.neonGlow(AppTheme.accentIndigo),
                        ),
                        child: ElevatedButton(
                          onPressed: onSave,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('SAVE',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                ],
              )
            else
              Text(value,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
