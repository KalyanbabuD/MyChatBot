import 'package:encrypt/encrypt.dart' as encrypt;

class EncryptionService {
  // A static key for demonstration. In a production app, this should be handled
  // with a more secure key management strategy (e.g., derived from user credentials).
  static final _key = encrypt.Key.fromUtf8('my32charultrasecretkeyfornexusai');
  // Use a static IV for demonstration so it persists across sessions.
  // In production, generate a random IV per message and store it with the ciphertext.
  static final _iv = encrypt.IV.fromUtf8('my16byteivkey123');
  static final _encrypter = encrypt.Encrypter(encrypt.AES(_key));

  static String encryptText(String text) {
    if (text.isEmpty) return text;
    final encrypted = _encrypter.encrypt(text, iv: _iv);
    return encrypted.base64;
  }

  static String decryptText(String encryptedBase64) {
    if (encryptedBase64.isEmpty) return encryptedBase64;
    try {
      final decrypted = _encrypter.decrypt64(encryptedBase64, iv: _iv);
      return decrypted;
    } catch (e) {
      // Logic for fallback/legacy handling:
      // Instead of an alarmist print, we return a string the UI can handle specifically.
      return "[Decryption Error: Legacy or corrupted data]";
    }
  }
}
