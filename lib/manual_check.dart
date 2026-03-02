import 'package:encrypt/encrypt.dart' as encrypt;

void main() {
  // 1. Copy the value from your Firestore screenshot
  const encryptedBase64 = "X4hGSkBZQLD9NHNch9cEPg==";

  // 2. These are the current credentials in your EncryptionService
  final key = encrypt.Key.fromUtf8('my32charultrasecretkeyfornexusai');
  final iv = encrypt.IV.fromUtf8('my16byteivkey123');

  // 3. Set up the Decrypter
  final encrypter = encrypt.Encrypter(encrypt.AES(key));

  try {
    // 4. Perform the decryption
    final decrypted = encrypter.decrypt64(encryptedBase64, iv: iv);
    print("Decrypted Message: $decrypted");
  } catch (e) {
    print(
        "Error: Could not decrypt. This likely means the Key or IV has changed since this message was sent.");
  }
}
