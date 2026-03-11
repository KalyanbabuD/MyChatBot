import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/app_user.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  // Track the current user
  Stream<User?> get userStream => _auth.authStateChanges();

  // Get current user's data as a stream
  Stream<AppUser?> getUserDataStream() {
    return _auth.authStateChanges().asyncMap((user) async {
      if (user == null) return null;
      return await getUserDetails(user.uid);
    });
  }

  // Sign up with Email/Password
  Future<UserCredential?> signUp(
      String email, String password, String displayName) async {
    try {
      UserCredential result = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      User? user = result.user;
      if (user != null) {
        await user.updateDisplayName(displayName);
        // Ensure user document exists (only if missing)
        final userDoc = await _db.collection('users').doc(user.uid).get();
        if (!userDoc.exists) {
          await _db.collection('users').doc(user.uid).set({
            'uid': user.uid,
            'email': user.email,
            'displayName': displayName,
            'photoUrl': user.photoURL,
            'about': 'Hey there! I am using My WhatsApp.',
          });
        }
      }
      return result;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'weak-password') {
        throw 'The password provided is too weak.';
      } else if (e.code == 'email-already-in-use') {
        throw 'An account already exists for that email.';
      } else if (e.code == 'invalid-email') {
        throw 'Please enter a valid email address.';
      }
      throw e.message ?? 'An unknown error occurred.';
    } catch (e) {
      debugPrint("SignUp Error: $e");
      throw 'An error occurred during sign up.';
    }
  }

  // Sign in with Email/Password
  Future<UserCredential?> signIn(String email, String password) async {
    try {
      UserCredential result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      User? user = result.user;
      if (user != null) {
        // Ensure user document exists with details
        await _db.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'email': user.email,
        }, SetOptions(merge: true));
      }
      return result;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' ||
          e.code == 'invalid-email' ||
          e.code == 'invalid-credential') {
        throw 'No user found for that email, or incorrect password.';
      } else if (e.code == 'wrong-password') {
        throw 'Wrong password provided for that user.';
      } else if (e.code == 'user-disabled') {
        throw 'This user account has been disabled.';
      }
      throw e.message ?? 'An unknown error occurred.';
    } catch (e) {
      debugPrint("SignIn Error: $e");
      throw 'An error occurred during sign in.';
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _googleSignIn.signOut();
    return await _auth.signOut();
  }

  // Password Reset
  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        throw 'No user found with this email.';
      } else if (e.code == 'invalid-email') {
        throw 'Please enter a valid email address.';
      }
      throw e.message ?? 'Failed to send password reset email.';
    } catch (e) {
      debugPrint("ResetPassword Error: $e");
      throw 'An error occurred while resetting password.';
    }
  }

  // Sign in with Google
  Future<UserCredential?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null;

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      UserCredential result = await _auth.signInWithCredential(credential);
      User? user = result.user;
      if (user != null) {
        final userDoc = await _db.collection('users').doc(user.uid).get();
        if (!userDoc.exists) {
          // New user from Google
          await _db.collection('users').doc(user.uid).set({
            'uid': user.uid,
            'email': user.email,
            'displayName': user.displayName,
            'photoUrl': user.photoURL,
            'about': 'Hey there! I am using My WhatsApp.',
          });
        } else {
          // Existing user, just update email/uid to be safe but keep existing photo/about
          await _db.collection('users').doc(user.uid).update({
            'uid': user.uid,
            'email': user.email,
          });
        }
      }
      return result;
    } catch (e) {
      debugPrint("Google Sign-In Error: $e");
      return null;
    }
  }

  // Get user details from Firestore
  Future<AppUser?> getUserDetails(String uid) async {
    try {
      DocumentSnapshot doc = await _db.collection('users').doc(uid).get();
      if (doc.exists) {
        return AppUser.fromMap(doc.data() as Map<String, dynamic>);
      }
      return null;
    } catch (e) {
      debugPrint("GetUserDetails Error: $e");
      return null;
    }
  }

  // Update user profile in Firebase Auth and Firestore
  Future<void> updateUserProfile(
      {String? displayName, String? photoUrl, String? about}) async {
    User? user = _auth.currentUser;
    if (user == null) return;

    Map<String, dynamic> data = {};
    if (displayName != null) {
      await user.updateDisplayName(displayName);
      data['displayName'] = displayName;
    }
    if (photoUrl != null) {
      // Only update Firebase Auth's photoURL if it's a standard URL.
      // Base64 strings are too long and will cause an error (2048 chars limit).
      if (photoUrl.startsWith('http')) {
        await user.updatePhotoURL(photoUrl);
      }
      data['photoUrl'] = photoUrl;
    }
    if (about != null) {
      data['about'] = about;
    }

    if (data.isNotEmpty) {
      await _db.collection('users').doc(user.uid).update(data);
    }
  }
}
