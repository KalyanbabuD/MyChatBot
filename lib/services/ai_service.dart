import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_vertexai/firebase_vertexai.dart';
import 'package:flutter/foundation.dart';

class AIService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  late final GenerativeModel _model;

  AIService() {
    // Firebase Vertex AI doesn't need a hardcoded API key!
    // It uses your Firebase project's credentials automatically.
    _model =
        FirebaseVertexAI.instanceFor(location: 'us-central1').generativeModel(
      model: 'gemini-2.0-flash',
    );
  }

  // Send message to AI and persist
  Future<void> sendMessage(String text) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final userMessage = {
      'text': text,
      'isUser': true,
      'timestamp': FieldValue.serverTimestamp(),
    };

    // 1. Save user message
    await _db
        .collection('users')
        .doc(user.uid)
        .collection('ai_messages')
        .add(userMessage);

    try {
      // 2. Get AI Response using Firebase Vertex AI
      final content = [Content.text(text)];
      final response = await _model.generateContent(content);
      final responseText = response.text;

      if (responseText != null) {
        final aiMessage = {
          'text': responseText,
          'isUser': false,
          'timestamp': FieldValue.serverTimestamp(),
        };

        // 3. Save AI response
        await _db
            .collection('users')
            .doc(user.uid)
            .collection('ai_messages')
            .add(aiMessage);
      }
    } catch (e) {
      debugPrint("AI Service Error: $e");
      final errorMessage = {
        'text': "Sorry, I'm having trouble connecting right now. Error: $e",
        'isUser': false,
        'timestamp': FieldValue.serverTimestamp(),
      };
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('ai_messages')
          .add(errorMessage);
    }
  }

  // Get AI messages stream
  Stream<QuerySnapshot> getMessagesStream() {
    final user = _auth.currentUser;
    if (user == null) return const Stream.empty();

    return _db
        .collection('users')
        .doc(user.uid)
        .collection('ai_messages')
        .orderBy('timestamp', descending: false)
        .snapshots();
  }

  // Clear AI chat history
  Future<void> clearHistory() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final collection =
        _db.collection('users').doc(user.uid).collection('ai_messages');
    final snapshots = await collection.get();

    for (var doc in snapshots.docs) {
      await doc.reference.delete();
    }
  }
}
