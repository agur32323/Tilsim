import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:fisilti/i18n/i18n.dart';

// Tema (Home/Notifications ile uyumlu)
const _bg = Color(0xFF0A0F17);
const _card = Color(0xFF1F2633);
const _stroke = Color(0xFF2C3442);
const _text = Colors.white;
const _muted = Colors.white70;
const _accent = Color(0xFF39E58C);

// Kategori emojileri – HomeScreen’dekiyle eşle uyarlayabilirsin
const Map<String, String> _storyCategories = {
  'Genel': '💬',
  'Günlük': '📝',
  'Komik': '😂',
  'Duygusal': '💟',
  'Ayrılık': '💔',
  'Fantezi': '✨',
  'İlk kez': '🌱',
};

class StoryDetailScreen extends StatefulWidget {
  final String storyId;
  const StoryDetailScreen({super.key, required this.storyId});

  @override
  State<StoryDetailScreen> createState() => _StoryDetailScreenState();
}

class _StoryDetailScreenState extends State<StoryDetailScreen> {
  final _fs = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  final _commentCtrl = TextEditingController();
  bool _sending = false;

  String get _uid => _auth.currentUser?.uid ?? '';

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  // --- utils ---
  String _timeAgo(BuildContext context, DateTime date) {
    final i18n = I18n.of(context);
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return i18n.t('time.justNow');
    if (diff.inMinutes < 60) {
      return i18n.t('time.minutesAgo', vars: {'n': diff.inMinutes.toString()});
    }
    if (diff.inHours < 24) {
      return i18n.t('time.hoursAgo', vars: {'n': diff.inHours.toString()});
    }
    return i18n.t('time.daysAgo', vars: {'n': diff.inDays.toString()});
  }

  Future<Map<String, dynamic>?> _getUser(String uid) async {
    try {
      final d = await _fs.collection('users').doc(uid).get();
      return d.data();
    } catch (_) {
      return null;
    }
  }

  // --- beğeni ---
  Future<void> _toggleLike(
    BuildContext context,
    DocumentSnapshot storyDoc,
  ) async {
    final i18n = I18n.of(context);
    if (_uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.t('snack.loginRequired.like'))),
      );
      return;
    }

    final likes = List<String>.from((storyDoc['likes'] ?? []) as List);
    final owner = (storyDoc['uid'] ?? '').toString();

    final ref = storyDoc.reference;
    final liked = likes.contains(_uid);
    if (liked) {
      await ref.update({
        'likes': FieldValue.arrayRemove([_uid]),
      });
    } else {
      await ref.update({
        'likes': FieldValue.arrayUnion([_uid]),
      });

      // kendin değilse sahibine bildirim
      if (owner.isNotEmpty && owner != _uid) {
        await _fs
            .collection('users')
            .doc(owner)
            .collection('notifications')
            .add({
              'type': 'like',
              'actorUid': _uid,
              'storyId': storyDoc.id,
              'createdAt': FieldValue.serverTimestamp(),
              'isRead': false,
            });
      }
    }
  }

  Future<void> _showLikers(BuildContext context, List<String> likedUids) async {
    final i18n = I18n.of(context);

    if (likedUids.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(i18n.t('likes.empty'))));
      return;
    }
    final docs = await Future.wait(
      likedUids.map((u) => _fs.collection('users').doc(u).get()),
    );
    final items = docs.map((d) {
      final m = d.data() as Map<String, dynamic>?;
      return {
        'uid': d.id,
        'name': m?['displayName'] ?? i18n.t('common.anonymous'),
        'b64': m?['profileImageBase64'] as String? ?? '',
      };
    }).toList();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          i18n.t('likes.title'),
          style: const TextStyle(color: _text),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(color: _stroke),
            itemBuilder: (_, i) {
              final it = items[i];
              final img = it['b64']!.isNotEmpty
                  ? CircleAvatar(
                      radius: 18,
                      backgroundImage: MemoryImage(base64Decode(it['b64']!)),
                    )
                  : const CircleAvatar(radius: 18, child: Icon(Icons.person));
              return ListTile(
                leading: img,
                title: Text(it['name']!, style: const TextStyle(color: _text)),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              i18n.t('dialog.close'),
              style: const TextStyle(color: _accent),
            ),
          ),
        ],
      ),
    );
  }

  // --- yorum ekle ---
  Future<void> _addComment(
    BuildContext context,
    DocumentReference storyRef,
  ) async {
    final i18n = I18n.of(context);

    if (_uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.t('snack.loginRequired.comment'))),
      );
      return;
    }

    final text = _commentCtrl.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      final userDoc = await _fs.collection('users').doc(_uid).get();
      final name = userDoc.data()?['displayName'] ?? i18n.t('common.anonymous');

      await storyRef.update({
        'comments': FieldValue.arrayUnion([
          {
            'userId': _uid,
            'displayName': name,
            'text': text,
            'timestamp': Timestamp.now(),
          },
        ]),
      });

      // hikaye sahibine bildirim
      final storySnap = await storyRef.get();
      final owner = (storySnap['uid'] ?? '').toString();
      if (owner.isNotEmpty && owner != _uid) {
        await _fs
            .collection('users')
            .doc(owner)
            .collection('notifications')
            .add({
              'type': 'comment',
              'actorUid': _uid,
              'storyId': storyRef.id,
              'createdAt': FieldValue.serverTimestamp(),
              'isRead': false,
            });
      }

      _commentCtrl.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);
    final ref = _fs.collection('stories').doc(widget.storyId);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0D1B2A), _bg],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: _text),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            i18n.t('story.title'),
            style: const TextStyle(color: _text),
          ),
          centerTitle: true,
        ),
        body: StreamBuilder<DocumentSnapshot>(
          stream: ref.snapshots(),
          builder: (_, s) {
            if (s.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: _text),
              );
            }
            if (!s.hasData || !s.data!.exists) {
              return Center(
                child: Text(
                  i18n.t('story.notFound'),
                  style: const TextStyle(color: _muted),
                ),
              );
            }

            final m = s.data!.data() as Map<String, dynamic>;
            final owner = (m['uid'] ?? '').toString();
            final content = (m['content'] ?? '').toString();
            final category = (m['category'] ?? 'Genel').toString();
            final emoji =
                (m['categoryEmoji'] ?? _storyCategories[category] ?? '💬')
                    .toString();
            final ts =
                (m['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
            final likes = List<String>.from(m['likes'] ?? []);
            final comments = List<Map<String, dynamic>>.from(
              m['comments'] ?? [],
            );
            final isLiked = likes.contains(_uid);

            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    children: [
                      // Kart görünümü
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _stroke, width: 1),
                          color: _card.withOpacity(.98),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(.35),
                              blurRadius: 18,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Üst satır: kategori + kullanıcı
                            Row(
                              children: [
                                _CategoryPill(
                                  color: _categoryColor(category),
                                  emoji: emoji,
                                  label: category.toUpperCase(),
                                ),
                                const Spacer(),
                                FutureBuilder<Map<String, dynamic>?>(
                                  future: _getUser(owner),
                                  builder: (_, u) {
                                    final map = u.data; // <- getter
                                    final name =
                                        map?['displayName'] ??
                                        i18n.t('common.anonymous');
                                    final b64 =
                                        (map?['profileImageBase64'] ?? '')
                                            as String;
                                    final avatar = b64.isNotEmpty
                                        ? CircleAvatar(
                                            radius: 16,
                                            backgroundImage: MemoryImage(
                                              base64Decode(b64),
                                            ),
                                          )
                                        : const CircleAvatar(
                                            radius: 16,
                                            child: Icon(Icons.person),
                                          );
                                    return Row(
                                      children: [
                                        avatar,
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: const TextStyle(
                                                color: _text,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              _timeAgo(context, ts),
                                              style: const TextStyle(
                                                color: _muted,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // İçerik
                            Text(
                              content,
                              style: const TextStyle(
                                color: _text,
                                fontSize: 16,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Alt aksiyonlar
                            Row(
                              children: [
                                InkWell(
                                  onTap: () => _toggleLike(context, s.data!),
                                  onLongPress: () =>
                                      _showLikers(context, likes),
                                  borderRadius: BorderRadius.circular(24),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.05),
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isLiked
                                              ? Icons.favorite
                                              : Icons.favorite_border,
                                          size: 18,
                                          color: Colors.redAccent,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${likes.length}',
                                          style: const TextStyle(
                                            color: _text,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.05),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.mode_comment_outlined,
                                        size: 18,
                                        color: Color(0xFFF5C04F),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${comments.length}',
                                        style: const TextStyle(
                                          color: _text,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Yorumlar başlığı
                      Text(
                        i18n.t('comments.title'),
                        style: const TextStyle(
                          color: _text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),

                      if (comments.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            i18n.t('comments.empty'),
                            style: const TextStyle(color: _muted),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: comments.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 12, color: _stroke),
                          itemBuilder: (_, i) {
                            final c = comments[i];
                            final cTs =
                                (c['timestamp'] as Timestamp?)?.toDate() ??
                                DateTime.now();
                            final mine = c['userId'] == _uid;
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                (c['displayName'] ?? i18n.t('common.anonymous'))
                                    .toString(),
                                style: const TextStyle(
                                  color: _text,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(
                                    (c['text'] ?? '').toString(),
                                    style: const TextStyle(color: _muted),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _timeAgo(context, cTs),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: mine
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: _muted,
                                        size: 20,
                                      ),
                                      onPressed: () async {
                                        await ref.update({
                                          'comments': FieldValue.arrayRemove([
                                            c,
                                          ]),
                                        });
                                      },
                                    )
                                  : null,
                            );
                          },
                        ),
                    ],
                  ),
                ),

                // Yorum yazma alanı
                SafeArea(
                  top: false,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF111620).withOpacity(.65),
                      border: const Border(top: BorderSide(color: _stroke)),
                    ),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF161A23),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _stroke),
                            ),
                            child: TextField(
                              controller: _commentCtrl,
                              minLines: 1,
                              maxLines: 5,
                              style: const TextStyle(color: _text),
                              decoration: InputDecoration(
                                hintText: i18n.t('comments.placeholder'),
                                hintStyle: const TextStyle(color: _muted),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: _sending
                              ? null
                              : () => _addComment(context, ref),
                          icon: _sending
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, color: _accent),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Color _categoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'ilk kez':
        return const Color(0xFF8B4513);
      case 'fantezi':
        return const Color(0xFFD2691E);
      case 'duygusal':
        return const Color(0xFF708090);
      case 'ayrılık':
        return const Color(0xFF8B0000);
      case 'günlük':
        return const Color(0xFFD2B48C);
      case 'genel':
        return const Color(0xFF808080);
      case 'komik':
        return const Color(0xFF696969);
      default:
        return const Color(0xFF4A4A4A);
    }
  }
}

class _CategoryPill extends StatelessWidget {
  final Color color;
  final String emoji;
  final String label;
  const _CategoryPill({
    required this.color,
    required this.emoji,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        border: Border.all(color: color.withOpacity(0.45)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: _text,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
