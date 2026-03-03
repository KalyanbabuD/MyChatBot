import 'package:google_generative_ai/google_generative_ai.dart';

void main() async {
  const apiKey = 'AIzaSyDdNTcLptCHCC148AiBviO6a1wro_VpP30';
  const modelStr = 'gemini-1.5-flash';
  print('Testing model: $modelStr');
  try {
    final model = GenerativeModel(model: modelStr, apiKey: apiKey);
    final response = await model.generateContent([Content.text('Hello')]);
    print('Response: ${response.text}');
  } catch (e) {
    print('Error caught: $e');
  }
}
