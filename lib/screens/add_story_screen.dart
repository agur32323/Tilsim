import 'dart:io';

import 'package:fisilti/services/moderation_service.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fisilti/i18n/i18n.dart';
// NEW
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
// NEW: mime tipi için
import 'package:mime/mime.dart';

/// 🏷️ Kategori anahtarları (TR string’leri DB’de aynen kalacak)
const Map<String, String> storyCategories = {
  'Genel': '💬',
  'Aşk': '❤️',
  'Komik': '😂',
  'Hüzünlü': '😔',
  'Fantezi': '🔥',
  'İlk Kez': '🔞',
  'Ayrılık': '💔',
  'Günlük': '✍️',
};

class AddStoryScreen extends StatefulWidget {
  const AddStoryScreen({super.key});

  @override
  State<AddStoryScreen> createState() => _AddStoryScreenState();
}

class _AddStoryScreenState extends State<AddStoryScreen> {
  // —— Tema paleti
  static const Color _bgTop = Color(0xFF0D1B2A);
  static const Color _bgBottom = Color(0xFF0A0F17);
  static const Color _card = Color(0xFF1F2633);
  static const Color _cardStroke = Color(0xFF2C3442);
  static const Color _glass = Color(0xFF111620);
  static const Color _text = Colors.white;
  static const Color _muted = Colors.white70;
  static const Color _accent = Color(0xFF39E58C);

  final TextEditingController _controller = TextEditingController();
  bool _isPosting = false;
  String? _selectedCategory; // TR anahtar saklıyoruz (DB ile uyum)

  // — seçilen fotoğraf (isteğe bağlı)
  File? _pickedImage;
  // — yükleme progress
  bool _isUploadingImage = false;

  @override
  void initState() {
    super.initState();
    _selectedCategory = storyCategories.keys.first;
  }

  // — galeriden foto seç
  Future<void> _pickImage() async {
    final i18n = I18n.read(context);
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (x == null) return;

      // Basit MIME kontrolü
      final mime = lookupMimeType(x.path) ?? '';
      final allowed = [
        'image/jpeg',
        'image/png',
        'image/webp',
        'image/heic',
        'image/heif',
      ];
      if (!allowed.any((t) => mime.startsWith(t.split('/').first))) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Desteklenmeyen dosya türü.')),
        );
        return;
      }

      setState(() => _pickedImage = File(x.path));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(i18n.t('add.photo.pickFail'))));
    }
  }

  Future<String?> _uploadImageToStorage({
    required String ownerUid,
    required String storyId,
  }) async {
    if (_pickedImage == null) return null;

    setState(() => _isUploadingImage = true);
    try {
      final file = _pickedImage!;
      final mime = lookupMimeType(file.path) ?? 'image/jpeg';

      // Dosya adını hep JPG yapalım:
      final fileName = storyId.endsWith('.jpg') ? storyId : '$storyId.jpg';

      final ref = FirebaseStorage.instance
          .ref()
          .child('stories')
          .child(ownerUid)
          .child(fileName);

      final meta = SettableMetadata(
        contentType: mime,
        cacheControl: 'public,max-age=3600',
      );

      final task = await ref.putFile(file, meta);
      final url = await ref.getDownloadURL();

      debugPrint('✅ Storage upload OK: ${task.bytesTransferred} bytes');
      debugPrint('✅ DownloadURL: $url');

      return url;
    } catch (e, st) {
      debugPrint('❌ Storage upload FAIL: $e\n$st');
      final i18n = I18n.read(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            i18n.t('add.photo.uploadFail') == 'add.photo.uploadFail'
                ? 'Görsel yüklenemedi.'
                : i18n.t('add.photo.uploadFail'),
          ),
        ),
      );
      return null;
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _submitStory() async {
    final i18n = I18n.read(context);
    final content = _controller.text.trim();

    // 🔴 ÖNEMLİ: Artık metin ZORUNLU değil. En azından metin veya görselden biri olmalı.
    final hasText = content.isNotEmpty;
    final hasImage = _pickedImage != null;

    if ((!hasText && !hasImage) || _selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen metin yazın veya görsel seçin.')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Devam etmek için giriş yapın.')),
      );
      return;
    }

    setState(() => _isPosting = true);

    // — Metin moderasyonu (varsa)
    if (hasText) {
      try {
        final result = await ModerationService.checkContent(content);

        if (!result.isSafe) {
          final rewritten = await ModerationService.rewriteContent(content);
          _controller.clear();

          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();
          final displayName =
              userDoc.data()?['displayName'] ?? i18n.t('common.anonymous');

          await FirebaseFirestore.instance.collection('flagged_stories').add({
            'uid': user.uid,
            'displayName': displayName,
            'content': content,
            'flaggedCategories': result.flaggedCategories,
            'timestamp': FieldValue.serverTimestamp(),
          });

          if (!mounted) return;
          await showDialog(
            context: context,
            builder: (context) => AlertDialog(
              backgroundColor: _card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: _cardStroke),
              ),
              title: Text(
                i18n.t('add.moderation.title'),
                style: const TextStyle(
                  color: _text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i18n.t('add.moderation.desc'),
                    style: const TextStyle(color: _muted),
                  ),
                  const SizedBox(height: 12),
                  if (rewritten != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _glass.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _cardStroke),
                      ),
                      child: Text(
                        rewritten,
                        style: const TextStyle(color: _text, height: 1.4),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    '${i18n.t('add.moderation.flagged')}\n- ${result.flaggedCategories.join("\n- ")}',
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    if (rewritten != null) {
                      _controller.text = rewritten;
                    }
                    Navigator.pop(context);
                  },
                  child: Text(
                    i18n.t('add.moderation.useThis'),
                    style: const TextStyle(color: _accent),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    i18n.t('dialog.close'),
                    style: const TextStyle(color: Colors.white54),
                  ),
                ),
              ],
            ),
          );

          setState(() => _isPosting = false);
          return;
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(i18n.t('add.errors.server'))));
        }
        setState(() => _isPosting = false);
        return;
      }
    }

    // — Kaydet
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    final displayName =
        userDoc.data()?['displayName'] ?? i18n.t('common.anonymous');

    final stories = FirebaseFirestore.instance.collection('stories');
    // id’yi baştan üretelim ki storage path sabit olsun
    final newDoc = stories.doc();

    // (isteğe bağlı) fotoğrafı Storage’a yükle
    String? imageUrl;
    if (hasImage) {
      imageUrl = await _uploadImageToStorage(
        ownerUid: user.uid,
        storyId: '${newDoc.id}.jpg',
      );
    }

    await newDoc.set({
      'uid': user.uid,
      'displayName': displayName,
      'content': hasText ? content : '',
      'timestamp': FieldValue.serverTimestamp(),
      'likes': [],
      'comments': [],
      'category': _selectedCategory, // TR anahtar
      'categoryEmoji': storyCategories[_selectedCategory],
      'imageUrl': imageUrl ?? '',
    });

    setState(() => _isPosting = false);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_bgTop, _bgBottom],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: Colors.transparent,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0x00000000), Color(0x11000000)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          title: Text(
            i18n.t('add.title'),
            style: const TextStyle(
              color: _text,
              fontWeight: FontWeight.w800,
              fontSize: 20,
              letterSpacing: 0.2,
            ),
          ),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(Icons.edit_note, i18n.t('add.section.share')),
              const SizedBox(height: 10),
              _glassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _controller,
                      maxLines: 10,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 16,
                        height: 1.5,
                      ),
                      cursorColor: _text,
                      decoration: InputDecoration(
                        hintText: i18n.t('add.placeholder.story'),
                        hintStyle: const TextStyle(color: _muted),
                        border: InputBorder.none,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Metin boş bırakılabilir. Sadece görsel de paylaşabilirsiniz.',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // — Fotoğraf ekle / önizleme
              _sectionTitle(
                Icons.photo_library_outlined,
                'Fotoğraf Ekle - Add a Photo (optional)',
              ),
              const SizedBox(height: 10),
              _glassCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_pickedImage != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          _pickedImage!,
                          fit: BoxFit.cover,
                          width: double.infinity,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: _pickImage,
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('Görseli değiştir'),
                          ),
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => _pickedImage = null),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.redAccent,
                            ),
                            label: const Text('Görseli kaldır'),
                          ),
                        ],
                      ),
                    ] else
                      OutlinedButton.icon(
                        onPressed: _pickImage,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('Görsel ekle (isteğe bağlı)'),
                      ),
                    if (_isUploadingImage) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(minHeight: 3),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 22),
              _sectionTitle(Icons.category, i18n.t('add.section.category')),
              const SizedBox(height: 10),

              // —— Chip seçimi (etiketler lokalize)
              _glassCard(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: storyCategories.entries.map((e) {
                    final selected = _selectedCategory == e.key;
                    final displayLabel = _localizedCategory(e.key, i18n);
                    return _CategoryChip(
                      emoji: e.value,
                      valueKey: e.key,
                      displayLabel: displayLabel,
                      selected: selected,
                      onTap: () => setState(() => _selectedCategory = e.key),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 26),
              _primaryButton(
                onTap: (_isPosting || _isUploadingImage) ? null : _submitStory,
                label: _isPosting
                    ? i18n.t('add.buttons.posting')
                    : i18n.t('add.buttons.post'),
                icon: _isPosting ? Icons.hourglass_empty : Icons.send_rounded,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // —— Parçacıklar

  Widget _glassCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _glass.withOpacity(0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardStroke),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 18,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 28, color: _muted),
        const SizedBox(width: 10),
        Text(
          text,
          style: const TextStyle(
            color: _text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _primaryButton({
    required VoidCallback? onTap,
    required String label,
    required IconData icon,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF34D399), _accent],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.28),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.black, size: 20),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// TR anahtarını alıp lokalize görünen etiket döndürür.
  String _localizedCategory(String trKey, I18n i18n) {
    switch (trKey) {
      case 'Genel':
        return i18n.t('cat.general');
      case 'Aşk':
        return i18n.t('cat.love');
      case 'Komik':
        return i18n.t('cat.funny');
      case 'Hüzünlü':
        return i18n.t('cat.sad');
      case 'Fantezi':
        return i18n.t('cat.fantasy');
      case 'İlk Kez':
        return i18n.t('cat.firstTime');
      case 'Ayrılık':
        return i18n.t('cat.breakup');
      case 'Günlük':
        return i18n.t('cat.diary');
      default:
        return trKey;
    }
  }
}

// —— Chip bileşeni
class _CategoryChip extends StatelessWidget {
  final String emoji;
  final String valueKey; // TR anahtar (renk eşlemesi için)
  final String displayLabel; // UI’da görünen lokalize metin
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.emoji,
    required this.valueKey,
    required this.displayLabel,
    required this.selected,
    required this.onTap,
  });

  Color _colorFor(String c) {
    switch (c.toLowerCase()) {
      case 'ilk kez':
        return const Color(0xFF8B4513);
      case 'fantezi':
        return const Color(0xFFD2691E);
      case 'hüzünlü':
        return const Color(0xFF708090);
      case 'ayrılık':
        return const Color(0xFF8B0000);
      case 'günlük':
        return const Color(0xFFD2B48C);
      case 'genel':
        return const Color(0xFF808080);
      case 'komik':
        return const Color(0xFF696969);
      case 'aşk':
        return const Color(0xFFE11D48);
      default:
        return const Color(0xFF4A4A4A);
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = _colorFor(valueKey);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? base.withOpacity(0.22) : const Color(0xFF161A23),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? base : const Color(0xFF2C3442),
            width: selected ? 1.2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            Text(
              displayLabel.toUpperCase(),
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
