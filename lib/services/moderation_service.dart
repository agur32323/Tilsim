import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

const Map<String, String> moderationCategoryTranslations = {
  "sexual": "🔞 Cinsel içerik",
  "hate": "❗ Nefret söylemi",
  "harassment": "🚫 Taciz",
  "self-harm": "💔 Kendine zarar verme",
  "sexual/minors": "🛑 Çocuklara yönelik cinsel içerik",
  "hate/threatening": "⚠️ Tehdit içeren nefret söylemi",
  "violence/graphic": "🩸 Grafik şiddet",
  "violence": "🔪 Şiddet",
};

class ModerationResult {
  final bool isSafe;
  final List<String> flaggedCategories;

  ModerationResult({required this.isSafe, required this.flaggedCategories});
}

class ModerationService {
  static String get _apiKey {
    final fromEnv = dotenv.env['OPENAI_API_KEY'];
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;

    const fromDefine = String.fromEnvironment(
      'OPENAI_API_KEY',
      defaultValue: '',
    );
    return fromDefine;
  }

  static const String _moderationUrl = 'https://api.openai.com/v1/moderations';
  static const String _chatUrl = 'https://api.openai.com/v1/chat/completions';

  /// Metni OpenAI Moderation ile kontrol eder
  static Future<ModerationResult> checkContent(String text) async {
    final key = _apiKey;
    if (key.isEmpty) {
      throw Exception(
        'OpenAI API anahtarı bulunamadı. .env dosyasına OPENAI_API_KEY ekleyin veya '
        '--dart-define=OPENAI_API_KEY=... ile geçin.',
      );
    }

    final response = await http.post(
      Uri.parse(_moderationUrl),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $key',
      },
      // OpenAI side: model alanı gerekli. Güncel model: "omni-moderation-latest"
      body: jsonEncode({'model': 'omni-moderation-latest', 'input': text}),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      // OpenAI moderations yanıt formatı:
      // { results: [ { flagged: bool, categories: { ... } } ] }
      final result = data['results'][0];
      final flagged = (result['flagged'] as bool?) ?? false;

      final categories = (result['categories'] as Map<String, dynamic>?) ?? {};
      final flaggedCats = <String>[];

      categories.forEach((k, v) {
        if (v == true) {
          flaggedCats.add(moderationCategoryTranslations[k] ?? k);
        }
      });

      return ModerationResult(isSafe: !flagged, flaggedCategories: flaggedCats);
    } else {
      throw Exception('Moderation API error: ${response.body}');
    }
  }

  /// Uygunsuz içeriği nazik ve paylaşılabilir hale yeniden yazar
  static Future<String?> rewriteContent(String original) async {
    final key = _apiKey;
    if (key.isEmpty) {
      throw Exception(
        'OpenAI API anahtarı bulunamadı. .env dosyasına OPENAI_API_KEY ekleyin veya '
        '--dart-define=OPENAI_API_KEY=... ile geçin.',
      );
    }

    final response = await http.post(
      Uri.parse(_chatUrl),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $key',
      },
      body: jsonEncode({
        'model': 'gpt-4o',
        'messages': [
          {
            'role': 'system',
            'content':
                'Aşağıdaki metni kurallara uygun, saygılı ve paylaşılabilir hale getir. '
                'Küfür, nefret söylemi, cinsellik ve saldırgan ifadeleri düzelt. '
                'Sadece yeniden yazılmış Türkçe metni ver.',
          },
          {'role': 'user', 'content': original},
        ],
        'temperature': 0.7,
      }),
    );

    if (response.statusCode == 200) {
      final body = utf8.decode(response.bodyBytes);
      final data = jsonDecode(body);
      return data['choices'][0]['message']['content']?.trim();
    } else {
      print("Rewrite error: ${response.body}");
      return null;
    }
  }
}
