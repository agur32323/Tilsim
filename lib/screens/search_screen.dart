import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fisilti/screens/add_story_screen.dart';
import 'package:flutter/material.dart';
import 'package:fisilti/screens/account_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fisilti/i18n/i18n.dart'; // ⬅️ eklendi

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  List<QueryDocumentSnapshot> _userResults = [];
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _currentUserId = FirebaseAuth.instance.currentUser?.uid;
  }

  // Kullanıcı arama
  Future<void> _searchUsers(String keyword) async {
    final q = keyword.trim();
    if (q.isEmpty) {
      setState(() => _userResults = []);
      return;
    }
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .where('displayName', isGreaterThanOrEqualTo: q)
        .where('displayName', isLessThanOrEqualTo: '$q\uf8ff')
        .get();

    setState(() => _userResults = snapshot.docs);
  }

  // Rastgele Hikaye
  Future<void> _showRandomStory() async {
    final i18n = I18n.read(context); // ⬅️ handler içinde read
    final randomChar = String.fromCharCode(Random().nextInt(26) + 97); // a-z
    final randomIdPrefix =
        '$randomChar${Random().nextInt(999999).toString().padLeft(6, '0')}';

    QuerySnapshot snapshot;
    try {
      snapshot = await FirebaseFirestore.instance
          .collection('stories')
          .orderBy(FieldPath.documentId)
          .startAt([randomIdPrefix])
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) {
        snapshot = await FirebaseFirestore.instance
            .collection('stories')
            .orderBy(FieldPath.documentId)
            .limit(1)
            .get();

        if (snapshot.docs.isEmpty) {
          snapshot = await FirebaseFirestore.instance
              .collection('stories')
              .orderBy(FieldPath.documentId, descending: true)
              .limit(1)
              .get();
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.t('search.random.loadError'))),
      );
      return;
    }

    if (snapshot.docs.isNotEmpty) {
      _showStoryDetailsDialog(snapshot.docs.first);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(i18n.t('search.random.notFound'))));
    }
  }

  // Hikaye Detay Dialog
  void _showStoryDetailsDialog(DocumentSnapshot storyDoc) async {
    final i18n = I18n.read(context); // ⬅️ dialog açılışında read
    final storyData = storyDoc.data() as Map<String, dynamic>;
    final storyId = storyDoc.id;
    final storyUid = storyData['uid'] as String?;
    final content =
        (storyData['content'] as String?) ?? i18n.t('search.random.noContent');
    final timestamp =
        (storyData['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
    List<String> likes = List<String>.from(storyData['likes'] ?? []);
    bool isLiked = likes.contains(_currentUserId);
    final List<Map<String, dynamic>> comments = List<Map<String, dynamic>>.from(
      storyData['comments'] ?? [],
    );
    final String category = storyData['category'] ?? 'Genel';
    final String categoryEmoji =
        storyData['categoryEmoji'] ?? (storyCategories[category] ?? '');

    String storyAuthorDisplayName =
        storyData['displayName'] ?? i18n.t('common.anonymous');

    if (storyUid != null) {
      final authorDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(storyUid)
          .get();
      if (authorDoc.exists) {
        storyAuthorDisplayName =
            authorDoc.data()?['displayName'] ?? storyAuthorDisplayName;
      }
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setStateInDialog) {
          return AlertDialog(
            backgroundColor: const Color(0xFF2C2C2C),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            actionsPadding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    i18n.t('search.random.title'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white70),
                  splashRadius: 20,
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Yazar + Kategori
                  GestureDetector(
                    onTap: () {
                      Navigator.of(context).pop();
                      if (storyUid != null) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                AccountScreen(profileUserId: storyUid),
                          ),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(i18n.t('search.userMissing'))),
                        );
                      }
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            storyAuthorDisplayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            '$categoryEmoji $category',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    content,
                    style: const TextStyle(color: Colors.white, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _formatRelative(timestamp),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  const Divider(color: Colors.white10),
                  const SizedBox(height: 8),

                  // Aksiyonlar
                  Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () async {
                          if (_currentUserId != null &&
                              _currentUserId!.isNotEmpty) {
                            final storyRef = FirebaseFirestore.instance
                                .collection('stories')
                                .doc(storyId);
                            if (isLiked) {
                              likes.remove(_currentUserId);
                              await storyRef.update({
                                'likes': FieldValue.arrayRemove([
                                  _currentUserId,
                                ]),
                              });
                            } else {
                              likes.add(_currentUserId!);
                              await storyRef.update({
                                'likes': FieldValue.arrayUnion([
                                  _currentUserId,
                                ]),
                              });
                            }
                            setStateInDialog(() => isLiked = !isLiked);
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  i18n.t('snack.loginRequired.like'),
                                ),
                              ),
                            );
                          }
                        },
                        child: Row(
                          children: [
                            Icon(
                              isLiked ? Icons.favorite : Icons.favorite_border,
                              color: isLiked
                                  ? Colors.redAccent
                                  : Colors.white70,
                              size: 22,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${likes.length}',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          Navigator.of(context).pop();
                          _showCommentsDialog(context, storyId);
                        },
                        child: Row(
                          children: [
                            const Icon(
                              Icons.comment,
                              color: Colors.white70,
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              i18n.t(
                                'search.comments.count',
                                vars: {'n': '${comments.length}'},
                              ),
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  i18n.t('dialog.close'),
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  if (storyUid != null) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AccountScreen(profileUserId: storyUid),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(i18n.t('search.userMissing'))),
                    );
                  }
                },
                child: Text(
                  i18n.t('search.random.openProfile'),
                  style: const TextStyle(color: Color(0xFF667eea)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // i18n relative time
  String _formatRelative(DateTime date) {
    final i18n = I18n.of(context); // build-time (dinler)
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return i18n.t('time.justNow');
    if (diff.inMinutes < 60) {
      return i18n.t('time.minutesAgo', vars: {'n': '${diff.inMinutes}'});
    }
    if (diff.inHours < 24) {
      return i18n.t('time.hoursAgo', vars: {'n': '${diff.inHours}'});
    }
    return i18n.t('time.daysAgo', vars: {'n': '${diff.inDays}'});
  }

  void _showCommentsDialog(BuildContext context, String storyId) {
    final i18n = I18n.read(context); // handler
    final TextEditingController commentController = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A1A),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateInModal) {
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.75,
                child: Column(
                  children: [
                    AppBar(
                      backgroundColor: const Color(0xFF1A1A1A),
                      elevation: 0,
                      title: Text(
                        i18n.t('comments.title'),
                        style: const TextStyle(color: Colors.white),
                      ),
                      centerTitle: true,
                      leading: IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(context),
                      ),
                      automaticallyImplyLeading: false,
                    ),
                    Expanded(
                      child: StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('stories')
                            .doc(storyId)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData || !snapshot.data!.exists) {
                            return const Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            );
                          }
                          final comments = List<Map<String, dynamic>>.from(
                            snapshot.data!['comments'] ?? [],
                          );
                          if (comments.isEmpty) {
                            return Center(
                              child: Text(
                                i18n.t('comments.empty'),
                                style: const TextStyle(color: Colors.white70),
                              ),
                            );
                          }
                          return ListView.builder(
                            physics: const BouncingScrollPhysics(),
                            itemCount: comments.length,
                            itemBuilder: (context, index) {
                              final c = comments[index];
                              final timestamp =
                                  (c['timestamp'] as Timestamp?)?.toDate() ??
                                  DateTime.now();
                              return ListTile(
                                title: Text(
                                  c['displayName'] ??
                                      i18n.t('common.anonymous'),
                                  style: const TextStyle(color: Colors.white),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c['text'] ?? '',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _formatRelative(timestamp),
                                      style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: c['userId'] == _currentUserId
                                    ? IconButton(
                                        icon: const Icon(
                                          Icons.delete,
                                          color: Colors.white54,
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
                        top: 4,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF2C2C2C),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: TextField(
                                controller: commentController,
                                style: const TextStyle(color: Colors.white),
                                decoration: InputDecoration(
                                  hintText: i18n.t('comments.placeholder'),
                                  hintStyle: const TextStyle(
                                    color: Colors.white54,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(28),
                            onTap: () async {
                              final text = commentController.text.trim();
                              if (text.isNotEmpty && _currentUserId != null) {
                                final userDoc = await FirebaseFirestore.instance
                                    .collection('users')
                                    .doc(_currentUserId)
                                    .get();
                                final displayName =
                                    userDoc.data()?['displayName'] ??
                                    i18n.t('common.anonymous');

                                final comment = {
                                  'userId': _currentUserId,
                                  'displayName': displayName,
                                  'text': text,
                                  'timestamp': Timestamp.now(),
                                };

                                await FirebaseFirestore.instance
                                    .collection('stories')
                                    .doc(storyId)
                                    .update({
                                      'comments': FieldValue.arrayUnion([
                                        comment,
                                      ]),
                                    });
                                commentController.clear();
                              } else if (_currentUserId == null) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        i18n.t('snack.loginRequired.comment'),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(
                                color: Color(0xFF667eea),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.send,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context); // ⬅️ build-time watch
    final searchField = Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2C2C),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.30),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: Colors.white12),
      ),
      child: TextField(
        controller: _controller,
        style: const TextStyle(color: Colors.white),
        cursorColor: Colors.white,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search, color: Colors.white70),
          suffixIcon: (_controller.text.isNotEmpty)
              ? IconButton(
                  icon: const Icon(Icons.clear, color: Colors.white70),
                  onPressed: () {
                    _controller.clear();
                    setState(() => _userResults = []);
                  },
                )
              : null,
          hintText: i18n.t('search.hint'),
          hintStyle: const TextStyle(color: Colors.white54),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 14,
          ),
        ),
        onChanged: (_) => setState(() {}), // suffixIcon görünürlüğü
        onSubmitted: (val) => _searchUsers(val),
      ),
    );

    final emptyWithRandom = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.search, size: 64, color: Colors.white.withOpacity(0.5)),
        const SizedBox(height: 14),
        Text(
          i18n.t('search.emptyPrompt'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 16),
        ),
        const SizedBox(height: 22),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _showRandomStory,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF667eea), Color(0xFF4c51bf)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.casino, color: Colors.white, size: 22),
                const SizedBox(width: 10),
                Text(
                  i18n.t('search.random.cta'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Column(
      children: [
        searchField,
        Expanded(
          child: (_userResults.isEmpty && _controller.text.isNotEmpty)
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.search_off,
                        size: 64,
                        color: Colors.white.withOpacity(0.5),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        i18n.t('search.noUser'),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                )
              : (_userResults.isEmpty && _controller.text.isEmpty)
              ? Center(child: emptyWithRandom)
              : ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  itemCount: _userResults.length,
                  itemBuilder: (context, index) {
                    final userDoc = _userResults[index];
                    final userData = userDoc.data() as Map<String, dynamic>;
                    final userId = userDoc.id;
                    final displayName =
                        userData['displayName'] ?? i18n.t('common.anonymous');
                    final profileBase64 = userData['profileImageBase64'];

                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                AccountScreen(profileUserId: userId),
                          ),
                        );
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2C2C2C),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.22),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            if (profileBase64 != null &&
                                (profileBase64 as String).isNotEmpty)
                              CircleAvatar(
                                radius: 24,
                                backgroundImage: MemoryImage(
                                  base64Decode(profileBase64),
                                ),
                              )
                            else
                              const CircleAvatar(
                                radius: 24,
                                backgroundColor: Color(0xFF1A1A1A),
                                child: Icon(Icons.person, color: Colors.white),
                              ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                ],
                              ),
                            ),
                            Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFF667eea),
                                shape: BoxShape.circle,
                              ),
                              child: IconButton(
                                tooltip: i18n.t('search.openProfileTooltip'),
                                icon: const Icon(
                                  Icons.person,
                                  color: Colors.white,
                                ),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          AccountScreen(profileUserId: userId),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
