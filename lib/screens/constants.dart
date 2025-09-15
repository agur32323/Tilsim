// lib/constants/story_categories.dart
import 'package:flutter/widgets.dart';
import 'package:fisilti/i18n/i18n.dart';

/// Eski kullanım için (context yoksa) Türkçe fallback:
const Map<String, String> storyCategoriesFallback = {
  'Genel': '💬',
  'Aşk': '❤️',
  'Komik': '😂',
  'Hüzünlü': '😔',
  'Fantezi': '🔥',
  'İlk Kez': '🔞',
  'Ayrılık': '💔',
  'Günlük': '✍️',
};

/// i18n anahtarları + emoji tablosu (etiketler runtime'da çevrilecek)
class _Cat {
  final String i18nKey;
  final String emoji;
  const _Cat(this.i18nKey, this.emoji);
}

const List<_Cat> _cats = [
  _Cat('cat.general', '💬'),
  _Cat('cat.love', '❤️'),
  _Cat('cat.funny', '😂'),
  _Cat('cat.sad', '😔'),
  _Cat('cat.fantasy', '🔥'),
  _Cat('cat.firstTime', '🔞'),
  _Cat('cat.breakup', '💔'),
  _Cat('cat.diary', '✍️'),
];

/// Context varsa bunu kullan: i18n'den localize başlık + aynı emoji
Map<String, String> storyCategoriesLocalized(BuildContext context) {
  final t = I18n.of(context);
  return {for (final c in _cats) t.t(c.i18nKey): c.emoji};
}

/// Context yoksa, dil kodunu elle verebilirsin (örn. dil seçme ekranında)
Map<String, String> storyCategoriesForLang(String langCode) {
  final t = I18n(langCode);
  return {for (final c in _cats) t.t(c.i18nKey): c.emoji};
}
