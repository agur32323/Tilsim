import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fisilti/screens/ChatGPT_screen.dart';
import 'package:fisilti/screens/account_screen.dart';
import 'package:fisilti/screens/add_story_screen.dart';
import 'package:fisilti/screens/inbox_screen.dart';
import 'package:fisilti/screens/notifications_screen.dart';
import 'package:fisilti/screens/search_screen.dart';
import 'package:flutter/material.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'login_screen.dart';
import 'package:fisilti/i18n/i18n.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // ---- Tema sabitleri (yalnızca görünüm için) ----
  static const Color _bgTop = Color(0xFF0D1B2A);
  static const Color _bgBottom = Color(0xFF0A0F17);
  static const Color _card = Color(0xFF1F2633);
  static const Color _cardStroke = Color(0xFF2C3442);
  static const Color _glass = Color(0xFF111620);
  static const Color _text = Colors.white;
  static const Color _muted = Colors.white70;
  static const Color _accent = Color(0xFF39E58C);

  int _selectedIndex = 0;
  String currentUserId = FirebaseAuth.instance.currentUser?.uid ?? "";
  String _selectedSortType = 'latest';

  // Engellenen kullanıcıları hafızada tut
  List<String> _blockedUids = [];

  final _pages = const [
    SearchScreen(),
    AddStoryScreen(),
    AccountScreen(), // Hesabım sekmesi
  ];

  @override
  void initState() {
    super.initState();
    _checkCurrentUser();
  }

  Future<void> _checkCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      });
    } else {
      setState(() => currentUserId = user.uid);
      await _refreshBlocked();
    }
  }

  Future<void> _refreshBlocked() async {
    try {
      final me = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUserId)
          .get();
      final blocked = List<String>.from(me.data()?['blockedUsers'] ?? []);
      if (mounted) setState(() => _blockedUids = blocked);
    } catch (_) {
      // sessiz geç
    }
  }

  // ===== Bildirim Helperı (Takip/Beğeni/Yorum) =====
  Future<void> _pushNotify({
    required String targetUid, // bildirimi kime yazacağız
    required String type, // 'follow' | 'like' | 'comment'
    String? storyId,
    String? extraText,
  }) async {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null || me == targetUid) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUid)
          .collection('notifications')
          .add({
            'type': type,
            'actorUid': me,
            'storyId': storyId,
            'extraText': extraText,
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
          });
    } catch (_) {}
  }

  // --- UGC: Şikâyet Et ---
  Future<void> _reportStory(BuildContext context, String storyId) async {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    String reason = 'spam';
    String note = '';

    // i18n’li seçenekler
    final reasonItems = <MapEntry<String, String>>[
      MapEntry('spam', tr('report.reason.spam', 'Spam')),
      MapEntry('abuse', tr('report.reason.abuse', 'Küfür/Hakaret')),
      MapEntry('hate', tr('report.reason.hate', 'Nefret Söylemi')),
      MapEntry('nudity', tr('report.reason.nudity', 'Cinsel İçerik')),
      MapEntry('other', tr('report.reason.other', 'Diğer')),
    ];

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (_, setS) => AlertDialog(
          backgroundColor: _card,
          title: Text(
            tr('report.title', 'Şikâyet Et'),
            style: const TextStyle(color: _text),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: reason,
                items: reasonItems
                    .map(
                      (e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                    )
                    .toList(),
                onChanged: (v) => setS(() => reason = v ?? 'spam'),
                decoration: const InputDecoration(labelText: 'Sebep'),
              ),
              const SizedBox(height: 8),
              const TextField(
                maxLines: 3,
                decoration: InputDecoration(labelText: 'Açıklama (opsiyonel)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('İptal'),
            ),
            TextButton(
              onPressed: () async {
                try {
                  await FirebaseFirestore.instance.collection('reports').add({
                    'storyId': storyId,
                    'reporterUid': FirebaseAuth.instance.currentUser?.uid ?? '',
                    'reason': reason,
                    'note': note,
                    'createdAt': FieldValue.serverTimestamp(),
                  });
                  if (mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Şikâyetin alındı.')),
                    );
                  }
                } catch (_) {
                  if (mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Şikâyet gönderilemedi.')),
                    );
                  }
                }
              },
              child: const Text('Gönder'),
            ),
          ],
        ),
      ),
    );
  }

  // --- UGC: Engelle / Engeli kaldır ---
  Future<void> _blockUser(String targetUid) async {
    if (currentUserId.isEmpty || targetUid.isEmpty) return;
    await FirebaseFirestore.instance.collection('users').doc(currentUserId).set(
      {
        'blockedUsers': FieldValue.arrayUnion([targetUid]),
      },
      SetOptions(merge: true),
    );
    await _refreshBlocked();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Kullanıcı engellendi.')));
  }

  Future<void> _unblockUser(String targetUid) async {
    if (currentUserId.isEmpty || targetUid.isEmpty) return;
    await FirebaseFirestore.instance.collection('users').doc(currentUserId).set(
      {
        'blockedUsers': FieldValue.arrayRemove([targetUid]),
      },
      SetOptions(merge: true),
    );
    await _refreshBlocked();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Engel kaldırıldı.')));
  }

  // -------- “Beğenenler” DİYALOĞU --------
  Future<void> _showLikesDialog(
    BuildContext context,
    List<String> likedUids,
  ) async {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    if (likedUids.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('likes.empty', 'Henüz beğeni yok.'))),
      );
      return;
    }

    final docs = await Future.wait(
      likedUids.map(
        (u) => FirebaseFirestore.instance.collection('users').doc(u).get(),
      ),
    );

    final items = docs.map((d) {
      final m = d.data() as Map<String, dynamic>?;
      return {
        'uid': d.id,
        'name': m?['displayName'] ?? 'Anonim Kullanıcı',
        'b64': m?['profileImageBase64'] as String?,
      };
    }).toList();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          tr('likes.title', 'Beğenenler'),
          style: const TextStyle(color: _text),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(color: _cardStroke),
            itemBuilder: (_, i) {
              final it = items[i];
              final avatar = (it['b64'] != null && it['b64']!.isNotEmpty)
                  ? CircleAvatar(
                      radius: 18,
                      backgroundImage: MemoryImage(base64Decode(it['b64']!)),
                    )
                  : const CircleAvatar(radius: 18, child: Icon(Icons.person));
              return ListTile(
                leading: avatar,
                title: Text(it['name']!, style: const TextStyle(color: _text)),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AccountScreen(profileUserId: it['uid']!),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Kapat', style: TextStyle(color: _accent)),
          ),
        ],
      ),
    );
  }

  // -------- FEEDLER --------
  Future<List<String>> _getFollowingUids() async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUserId)
          .get();
      if (userDoc.exists) {
        return List<String>.from(userDoc.data()?['following'] ?? []);
      }
    } catch (e) {
      debugPrint('Takip edilen kullanıcılar alınamadı: $e');
    }
    return [];
  }

  Widget buildFollowingStoryFeed() {
    final i18n = I18n.of(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    return FutureBuilder<List<String>>(
      future: _getFollowingUids(),
      builder: (context, followingSnapshot) {
        if (followingSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!followingSnapshot.hasData || followingSnapshot.data!.isEmpty) {
          return _EmptyFeed(
            text: tr(
              'feed.empty.followingNone',
              'Henüz takip edilen kullanıcı yok.',
            ),
          );
        }
        final followingUids = followingSnapshot.data!;
        if (followingUids.isEmpty) {
          return _EmptyFeed(
            text: tr(
              'feed.empty.followingNoPosts',
              'Takip ettiklerinizin henüz hikayesi yok.',
            ),
          );
        }

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('stories')
              .where('uid', whereIn: followingUids)
              .orderBy('timestamp', descending: true)
              .snapshots(),
          builder: (_, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return _EmptyFeed(
                text: tr(
                  'feed.empty.followingNoPosts',
                  'Takip ettiklerinizin henüz hikayesi yok.',
                ),
              );
            }

            // UGC filtre: isHidden veya engellenen yazar
            final stories = snapshot.data!.docs.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              final author = (data['uid'] ?? '') as String;
              final hidden = (data['isHidden'] ?? false) == true;
              if (hidden) return false;
              if (_blockedUids.contains(author)) return false;
              return true;
            }).toList();

            if (stories.isEmpty) {
              return _EmptyFeed(
                text: tr('feed.empty.none', 'Gösterilecek içerik yok.'),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: stories.length,
              itemBuilder: (context, i) {
                final doc = stories[i];
                final data = doc.data() as Map<String, dynamic>;
                final uid = data['uid'];
                final content = data['content'] ?? '';
                final category = data['category'] ?? 'Genel';
                final emoji =
                    data['categoryEmoji'] ?? storyCategories[category] ?? '';
                final timestamp = (data['timestamp'] as Timestamp).toDate();
                final likes = List<String>.from(data['likes'] ?? []);
                final isLiked = likes.contains(currentUserId);

                return _buildStoryCard(
                  doc,
                  data,
                  uid,
                  content,
                  category,
                  emoji,
                  timestamp,
                  likes,
                  isLiked,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget buildStoryFeed() {
    final i18n = I18n.of(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    Query q = FirebaseFirestore.instance.collection('stories');
    if (_selectedSortType == 'latest') {
      q = q.orderBy('timestamp', descending: true);
    } else if (_selectedSortType == 'popular') {
      q = q.orderBy('timestamp', descending: true);
    } else if (_selectedSortType == 'following') {
      return buildFollowingStoryFeed();
    } else {
      q = q
          .where('category', isEqualTo: _selectedSortType)
          .orderBy('timestamp', descending: true);
    }

    return StreamBuilder<QuerySnapshot>(
      stream: q.snapshots(),
      builder: (_, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              "Hikayeler yüklenirken hata: ${snapshot.error}",
              style: const TextStyle(color: Colors.redAccent),
            ),
          );
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          if (storyCategories.containsKey(_selectedSortType)) {
            return Center(
              child: Text(
                tr(
                  'feed.empty.categoryNone',
                  "'$_selectedSortType' kategorisinde henüz hikaye yok.",
                ),
                style: const TextStyle(color: _muted),
              ),
            );
          }
        }

        // UGC filtreleri uygula
        var stories = (snapshot.data?.docs ?? []).where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final author = (data['uid'] ?? '') as String;
          final hidden = (data['isHidden'] ?? false) == true;
          if (hidden) return false;
          if (_blockedUids.contains(author)) return false;
          return true;
        }).toList();

        if (stories.isEmpty) {
          return _EmptyFeed(
            text: tr('feed.empty.none', 'Henüz hiç hikaye yok.'),
          );
        }

        if (_selectedSortType == 'popular') {
          stories.sort((a, b) {
            final la =
                (a.data() as Map<String, dynamic>)['likes'] as List? ?? [];
            final lb =
                (b.data() as Map<String, dynamic>)['likes'] as List? ?? [];
            return lb.length.compareTo(la.length);
          });
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: stories.length,
          itemBuilder: (context, i) {
            final doc = stories[i];
            final data = doc.data() as Map<String, dynamic>;
            final uid = data['uid'];
            final content = data['content'] ?? '';
            final category = data['category'] ?? 'Genel';
            final emoji =
                data['categoryEmoji'] ?? storyCategories[category] ?? '';
            final ts =
                (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
            final likes = List<String>.from(data['likes'] ?? []);
            final isLiked = likes.contains(currentUserId);

            return _buildStoryCard(
              doc,
              data,
              uid,
              content,
              category,
              emoji,
              ts,
              likes,
              isLiked,
            );
          },
        );
      },
    );
  }

  // ---- Yardımcı: imageUrl alanını güvenle al
  String _extractImageUrl(Map<String, dynamic> data) {
    final raw =
        (data['imageUrl'] ??
                data['imageURL'] ?? // olası farklı yazımlar
                data['photoUrl'] ??
                '')
            .toString()
            .trim();
    if (raw == '-' || raw.toLowerCase() == 'null') return '';
    return raw;
  }

  // -------- KART --------
  Widget _buildStoryCard(
    DocumentSnapshot doc,
    Map<String, dynamic> data,
    String storyUid,
    String content,
    String category,
    String categoryEmoji,
    DateTime timestamp,
    List<String> likes,
    bool isLiked,
  ) {
    final i18n = I18n.of(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    // Görsel URL'sini güvenle çek ve sadece http(s) ise göster
    final String imageUrl = (data['imageUrl'] ?? '').toString().trim();
    final bool hasImage = imageUrl.startsWith('http');

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardStroke, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 18,
            offset: const Offset(0, 12),
          ),
        ],
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F2633), Color(0xFF222A38)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Üst: kategori + kullanıcı
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _CategoryPill(
                  color: _getCategoryColor(category),
                  emoji: categoryEmoji,
                  label: category.toUpperCase(),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AccountScreen(profileUserId: storyUid),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      _UserAvatar(uid: storyUid),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _UserName(uid: storyUid),
                          Text(
                            formatRelative(context, timestamp),
                            style: const TextStyle(color: _muted, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // İçerik
            Text(
              content,
              style: const TextStyle(color: _text, fontSize: 16, height: 1.5),
            ),

            // İçerik metninden SONRA:
            if (hasImage) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      height: 220,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(),
                    );
                  },
                  errorBuilder: (context, error, stack) {
                    return Container(
                      height: 220,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF161A23),
                        border: Border.all(color: _cardStroke),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white54,
                            size: 36,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Görsel yüklenemedi',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
            ] else
              const SizedBox(height: 14),

            // Alt: like / yorum / menü
            Row(
              children: [
                _ChipIcon(
                  icon: isLiked ? Icons.favorite : Icons.favorite_border,
                  color: Colors.redAccent,
                  label: '${likes.length}',
                  onTap: () async {
                    if (currentUserId.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr(
                              'snack.loginRequired.like',
                              'Beğenmek için giriş yapın.',
                            ),
                          ),
                        ),
                      );
                      return;
                    }
                    final ref = doc.reference;
                    if (isLiked) {
                      await ref.update({
                        'likes': FieldValue.arrayRemove([currentUserId]),
                      });
                    } else {
                      await ref.update({
                        'likes': FieldValue.arrayUnion([currentUserId]),
                      });
                      await _pushNotify(
                        targetUid: storyUid,
                        type: 'like',
                        storyId: doc.id,
                      );
                    }
                  },
                  onLongPress: () => _showLikesDialog(context, likes),
                ),
                const SizedBox(width: 10),
                _ChipIcon(
                  icon: Icons.mode_comment_outlined,
                  color: const Color(0xFFF5C04F),
                  label: "${(data['comments'] as List? ?? []).length}",
                  onTap: () => _showCommentsDialog(context, doc.id),
                ),
                const Spacer(),
                PopupMenuButton<String>(
                  color: _card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  onSelected: (value) async {
                    if (value == 'report') {
                      await _reportStory(context, doc.id);
                    } else if (value == 'block') {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('Kullanıcıyı engelle'),
                          content: const Text(
                            'Bu kullanıcının içeriklerini artık görmeyeceksiniz.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Vazgeç'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Engelle'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) await _blockUser(storyUid);
                    } else if (value == 'unblock') {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('Engeli kaldır'),
                          content: const Text(
                            'Bu kullanıcıyı tekrar görmeye başlayacaksınız.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Vazgeç'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Kaldır'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) await _unblockUser(storyUid);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'report',
                      child: Text('Şikâyet Et', style: TextStyle(color: _text)),
                    ),
                    PopupMenuItem(
                      value: 'block',
                      child: Text(
                        'Bu Kullanıcıyı Engelle',
                        style: TextStyle(color: _text),
                      ),
                    ),
                  ],
                  icon: const Icon(Icons.more_horiz, color: _muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // -------- YORUM MODAL --------
  void _showCommentsDialog(BuildContext context, String storyId) {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    final controller = TextEditingController();
    bool showEmoji = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return StatefulBuilder(
          builder: (_, setM) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              decoration: const BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: _cardStroke,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  AppBar(
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    title: Text(
                      tr('comments.title', 'Yorumlar'),
                      style: const TextStyle(color: _text),
                    ),
                    centerTitle: true,
                    leading: IconButton(
                      icon: const Icon(Icons.close, color: _text),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  Expanded(
                    child: StreamBuilder<DocumentSnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('stories')
                          .doc(storyId)
                          .snapshots(),
                      builder: (_, s) {
                        if (!s.hasData || !s.data!.exists) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final comments = List<Map<String, dynamic>>.from(
                          s.data!['comments'] ?? [],
                        );
                        if (comments.isEmpty) {
                          return Center(
                            child: Text(
                              tr('comments.empty', 'Henüz yorum yok.'),
                              style: const TextStyle(color: _muted),
                            ),
                          );
                        }
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                          separatorBuilder: (_, __) =>
                              const Divider(color: _cardStroke, height: 12),
                          itemCount: comments.length,
                          itemBuilder: (_, i) {
                            final c = comments[i];
                            final ts =
                                (c['timestamp'] as Timestamp?)?.toDate() ??
                                DateTime.now();
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                c['displayName'] ?? 'Anonim',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(
                                    c['text'] ?? '',
                                    style: const TextStyle(color: _muted),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatRelative(context, ts),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: c['userId'] == currentUserId
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: _muted,
                                        size: 20,
                                      ),
                                      onPressed: () async {
                                        await FirebaseFirestore.instance
                                            .collection('stories')
                                            .doc(storyId)
                                            .update({
                                              'comments':
                                                  FieldValue.arrayRemove([c]),
                                            });
                                      },
                                    )
                                  : null,
                            );
                          },
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(
                      left: 12,
                      right: 12,
                      bottom: MediaQuery.of(context).viewInsets.bottom + 12,
                      top: 8,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.emoji_emotions_outlined,
                            color: _muted,
                          ),
                          onPressed: () => setM(() => showEmoji = !showEmoji),
                        ),
                        Expanded(
                          child: TextField(
                            controller: controller,
                            style: const TextStyle(color: _text),
                            decoration: InputDecoration(
                              hintText: tr(
                                'comments.placeholder',
                                'Yorum yaz...',
                              ),
                              hintStyle: const TextStyle(color: _muted),
                              filled: true,
                              fillColor: const Color(0xFF161A23),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: _cardStroke,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: _cardStroke,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _accent),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.send_rounded, color: _accent),
                          onPressed: () async {
                            final text = controller.text.trim();
                            if (text.isEmpty) return;
                            if (currentUserId.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    tr(
                                      'snack.loginRequired.comment',
                                      'Yorum için giriş yapın.',
                                    ),
                                  ),
                                ),
                              );
                              return;
                            }
                            final userDoc = await FirebaseFirestore.instance
                                .collection('users')
                                .doc(currentUserId)
                                .get();
                            final displayName =
                                userDoc.data()?['displayName'] ?? 'Anonim';

                            await FirebaseFirestore.instance
                                .collection('stories')
                                .doc(storyId)
                                .update({
                                  'comments': FieldValue.arrayUnion([
                                    {
                                      'userId': currentUserId,
                                      'displayName': displayName,
                                      'text': text,
                                      'timestamp': Timestamp.now(),
                                    },
                                  ]),
                                });

                            // Bildirim
                            try {
                              final storySnap = await FirebaseFirestore.instance
                                  .collection('stories')
                                  .doc(storyId)
                                  .get();
                              final ownerUid = (storySnap.data()?['uid'] ?? '')
                                  .toString();
                              await _pushNotify(
                                targetUid: ownerUid,
                                type: 'comment',
                                storyId: storyId,
                                extraText: text,
                              );
                            } catch (_) {}

                            controller.clear();
                            setM(() => showEmoji = false);
                          },
                        ),
                      ],
                    ),
                  ),
                  if (showEmoji)
                    SizedBox(
                      height: 250,
                      child: EmojiPicker(
                        onEmojiSelected: (_, emoji) {},
                        config: const Config(),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // -------- ÜST FİLTRE / APPBAR --------
  void _showCategoryFilterDialog() {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        title: Text(
          tr('home.tab.categories', 'Kategoriler'),
          style: const TextStyle(color: _text),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: storyCategories.keys.map((c) {
              return ListTile(
                title: Text(
                  '${storyCategories[c]} $c',
                  style: const TextStyle(color: _text),
                ),
                onTap: () {
                  setState(() => _selectedSortType = c);
                  Navigator.pop(context);
                },
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _selectedSortType = 'latest');
              Navigator.pop(context);
            },
            child: const Text(
              'Filtreyi Temizle',
              style: TextStyle(color: _accent),
            ),
          ),
        ],
      ),
    );
  }

  Color _getCategoryColor(String category) {
    final c = (category.trim()).toLowerCase();
    const fallback = Color(0xFF4A4A4A);
    if ([
      'ilk kez',
      'ilkkez',
      'first time',
      'firsttime',
      'cat.firsttime',
      'cat.firstTime',
    ].contains(c)) {
      return const Color(0xFF8B4513);
    }
    if (['fantezi', 'fantasy', 'cat.fantasy'].contains(c)) {
      return const Color(0xFFD2691E);
    }
    if (['hüzünlü', 'duygusal', 'sad', 'cat.sad'].contains(c)) {
      return const Color(0xFF708090);
    }
    if (['ayrılık', 'breakup', 'cat.breakup'].contains(c)) {
      return const Color(0xFF8B0000);
    }
    if (['günlük', 'diary', 'cat.diary'].contains(c)) {
      return const Color(0xFFD2B48C);
    }
    if (['genel', 'general', 'cat.general'].contains(c)) {
      return const Color(0xFF808080);
    }
    if (['komik', 'funny', 'cat.funny'].contains(c)) {
      return const Color(0xFF696969);
    }
    return fallback;
  }

  // -------- UTIL (i18n relative time) --------
  String formatRelative(BuildContext context, DateTime dt) {
    final i18n = I18n.of(context);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) {
      return i18n.t('time.justNow') == 'time.justNow'
          ? 'Az önce'
          : i18n.t('time.justNow');
    }
    if (diff.inHours < 1) {
      final mins = diff.inMinutes;
      final t = i18n.t('time.minutesAgo', vars: {'n': '$mins'});
      return t == 'time.minutesAgo' ? '$mins dk önce' : t;
    }
    if (diff.inDays < 1) {
      final hrs = diff.inHours;
      final t = i18n.t('time.hoursAgo', vars: {'n': '$hrs'});
      return t == 'time.hoursAgo' ? '$hrs saat önce' : t;
    }
    final days = diff.inDays;
    final t = i18n.t('time.daysAgo', vars: {'n': '$days'});
    return t == 'time.daysAgo' ? '$days gün önce' : t;
  }

  void _onItemTapped(int i) {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    if (i == 2) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AddStoryScreen()),
      );
      return;
    }
    if (i == 3 && FirebaseAuth.instance.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'snack.loginRequired.profile',
              'Bu sayfaya erişmek için giriş yapın.',
            ),
          ),
        ),
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      return;
    }
    setState(() => _selectedIndex = i);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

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
            tr('home.title', 'Tılsım'),
            style: const TextStyle(
              color: _text,
              fontWeight: FontWeight.w800,
              fontSize: 20,
              letterSpacing: 0.2,
            ),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.favorite_border, color: Colors.pinkAccent),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NotificationsScreen(),
                  ),
                );
              },
            ),
            IconButton(
              icon: const Icon(
                Icons.smart_toy_outlined,
                color: Colors.greenAccent,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ChatGPTScreen()),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.message_outlined, color: _text),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const InboxScreen()),
                );
              },
            ),
          ],
          bottom: _selectedIndex == 0
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(70),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _glass.withOpacity(0.6),
                        border: Border.all(color: _cardStroke),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          _Segment(
                            label: tr('home.tab.newest', 'En Yeniler'),
                            selected: _selectedSortType == 'latest',
                            onTap: () =>
                                setState(() => _selectedSortType = 'latest'),
                          ),
                          _Segment(
                            label: tr('home.tab.mostLiked', 'En Beğenilen'),
                            selected: _selectedSortType == 'popular',
                            onTap: () =>
                                setState(() => _selectedSortType = 'popular'),
                          ),
                          _Segment(
                            label: tr('home.tab.following', 'Takip'),
                            selected: _selectedSortType == 'following',
                            onTap: () =>
                                setState(() => _selectedSortType = 'following'),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _showCategoryFilterDialog,
                            icon: const Icon(
                              Icons.tune_rounded,
                              color: _text,
                              size: 18,
                            ),
                            label: Text(
                              storyCategories.containsKey(_selectedSortType)
                                  ? '${storyCategories[_selectedSortType]} ${_selectedSortType}'
                                  : tr('home.tab.categories', 'Kategoriler'),
                              style: const TextStyle(
                                color: _text,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : null,
        ),
        body: IndexedStack(
          index: _selectedIndex,
          children: [
            buildStoryFeed(),
            const SearchScreen(),
            const AddStoryScreen(),
            AccountScreen(profileUserId: currentUserId),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: BottomNavigationBar(
                currentIndex: _selectedIndex,
                onTap: _onItemTapped,
                backgroundColor: _glass.withOpacity(0.9),
                type: BottomNavigationBarType.fixed,
                elevation: 0,
                selectedItemColor: _accent,
                unselectedItemColor: Colors.white60,
                selectedLabelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
                items: [
                  BottomNavigationBarItem(
                    icon: const Padding(
                      padding: EdgeInsets.only(bottom: 2),
                      child: Icon(Icons.home_rounded, size: 24),
                    ),
                    label: tr('nav.home', 'Ana Sayfa'),
                  ),
                  BottomNavigationBarItem(
                    icon: const Padding(
                      padding: EdgeInsets.only(bottom: 2),
                      child: Icon(Icons.search_rounded, size: 24),
                    ),
                    label: tr('nav.search', 'Ara'),
                  ),
                  BottomNavigationBarItem(
                    icon: const Padding(
                      padding: EdgeInsets.only(bottom: 2),
                      child: Icon(Icons.add_circle_rounded, size: 28),
                    ),
                    label: tr('nav.add', 'Ekle'),
                  ),
                  BottomNavigationBarItem(
                    icon: const Padding(
                      padding: EdgeInsets.only(bottom: 2),
                      child: Icon(Icons.person_rounded, size: 24),
                    ),
                    label: tr('nav.profile', 'Hesabım'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------ Küçük bileşenler ------------

class _Segment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        height: 36,
        decoration: BoxDecoration(
          color: selected
              ? _HomeScreenState._accent.withOpacity(0.17)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? _HomeScreenState._accent
                : _HomeScreenState._cardStroke,
            width: selected ? 1.2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: selected ? _HomeScreenState._accent : Colors.white70,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ),
    );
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
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _ChipIcon({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserAvatar extends StatelessWidget {
  final String uid;
  const _UserAvatar({required this.uid});
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (_, s) {
        if (!s.hasData || !s.data!.exists) return const _AvatarFallback();
        final m = s.data!.data() as Map<String, dynamic>;
        final b64 = (m['profileImageBase64'] ?? '') as String;
        if (b64.isEmpty) return const _AvatarFallback();
        return CircleAvatar(
          radius: 16,
          backgroundImage: MemoryImage(base64Decode(b64)),
        );
      },
    );
  }
}

class _UserName extends StatelessWidget {
  final String uid;
  const _UserName({required this.uid});
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (_, s) {
        String name = 'Anonim';
        if (s.hasData && s.data!.exists) {
          final m = s.data!.data() as Map<String, dynamic>;
          name = m['displayName'] ?? 'Anonim';
        }
        return Text(
          name,
          style: const TextStyle(
            color: _HomeScreenState._text,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        );
      },
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback();
  @override
  Widget build(BuildContext context) {
    return const CircleAvatar(
      radius: 16,
      backgroundColor: Color(0xFF161A23),
      child: Icon(Icons.person, color: Colors.white, size: 20),
    );
  }
}

class _EmptyFeed extends StatelessWidget {
  final String text;
  const _EmptyFeed({required this.text});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(text, style: const TextStyle(color: Colors.white60)),
    );
  }
}

// Hata durumunda küçük görsel kutusu
class _ImageErrorTile extends StatelessWidget {
  const _ImageErrorTile();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF161A23),
      child: const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Görsel yüklenemedi',
            style: TextStyle(color: Colors.white60),
          ),
        ),
      ),
    );
  }
}
