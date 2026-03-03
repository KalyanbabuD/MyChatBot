class AppUser {
  final String uid;
  final String email;
  final String displayName;
  final String? photoUrl;
  final String? about;

  final bool isOnline;

  AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.about,
    this.isOnline = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'about': about,
      'isOnline': isOnline,
    };
  }

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      uid: map['uid'] ?? '',
      email: map['email'] ?? '',
      displayName: map['displayName'] ?? '',
      photoUrl: map['photoUrl'],
      about: map['about'],
      isOnline: map['isOnline'] ?? false,
    );
  }
}
