// lib/screens/account_screen.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:fisilti/screens/add_story_screen.dart'; // storyCategories için
import 'package:fisilti/screens/settings_screen.dart';
import 'package:fisilti/screens/chat_screen.dart';

// i18n
import 'package:fisilti/i18n/i18n.dart';

class AccountScreen extends StatefulWidget {
  final String? profileUserId; // Görüntülenecek kullanıcının UID'si
  const AccountScreen({super.key, this.profileUserId});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  // ---- Tema ----
  static const _bgTop = Color(0xFF0D1B2A);
  static const _bgBot = Color(0xFF0A0F17);
  static const _glass = Color(0xFF111620);
  static const _card = Color(0xFF1F2633);
  static const _stroke = Color(0xFF2C3442);
  static const _text = Colors.white;
  static const _muted = Colors.white70;
  static const _accent = Color(0xFF39E58C);

  String? currentUserId;
  String? displayedUserId;

  bool isFollowing = false;
  int _selectedTab = 0; // 0: Paylaşılan, 1: Beğenilen

  @override
  void initState() {
    super.initState();
    currentUserId = FirebaseAuth.instance.currentUser?.uid;
    displayedUserId = widget.profileUserId ?? currentUserId;
    _checkIsFollowing();
  }

  Future<void> _checkIsFollowing() async {
    if (currentUserId == null ||
        displayedUserId == null ||
        currentUserId == displayedUserId) {
      setState(() => isFollowing = false);
      return;
    }

    final me = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .get();

    final following = List<String>.from(me.data()?['following'] ?? []);
    setState(() => isFollowing = following.contains(displayedUserId));
  }

  // ---- Profil resmi seç/yükle (sıkıştırılmış) ----
  Future<void> _pickAndUploadImage(String uid) async {
    final i18n = I18n.read(context);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;

      final compressed = await FlutterImageCompress.compressWithFile(
        File(picked.path).absolute.path,
        quality: 70,
        minWidth: 300,
        minHeight: 300,
        format: CompressFormat.jpeg,
      );
      if (compressed == null) throw Exception("compress-failed");

      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'profileImageBase64': base64Encode(compressed),
      });

      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(i18n.t("profile_image_updated"))));
    } catch (e) {
      debugPrint("Profil resmi yükleme hatası: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            i18n.t(
              "profile_image_update_failed",
              vars: {"error": e.toString()},
            ),
          ),
        ),
      );
    }
  }

  Future<void> _toggleFollow() async {
    final i18n = I18n.read(context);
    if (currentUserId == null ||
        displayedUserId == null ||
        currentUserId == displayedUserId)
      return;

    final meRef = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId);
    final himRef = FirebaseFirestore.instance
        .collection('users')
        .doc(displayedUserId);

    if (isFollowing) {
      await meRef.update({
        'following': FieldValue.arrayRemove([displayedUserId]),
      });
      await himRef.update({
        'followers': FieldValue.arrayRemove([currentUserId]),
      });
      final name = await _getDisplayName(displayedUserId!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(i18n.t("follow_stopped", vars: {"name": name})),
          ),
        );
      }
    } else {
      await meRef.set({
        'following': FieldValue.arrayUnion([displayedUserId]),
      }, SetOptions(merge: true));
      await himRef.set({
        'followers': FieldValue.arrayUnion([currentUserId]),
      }, SetOptions(merge: true));

      // Takip bildirimi
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(displayedUserId)
            .collection('notifications')
            .add({
              'type': 'follow',
              'actorUid': currentUserId,
              'createdAt': FieldValue.serverTimestamp(),
              'isRead': false,
            });
      } catch (e) {
        debugPrint('follow notification error: $e');
      }

      final name = await _getDisplayName(displayedUserId!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(i18n.t("follow_started", vars: {"name": name})),
          ),
        );
      }
    }
    if (mounted) setState(() => isFollowing = !isFollowing);
  }

  Future<void> _removeFollower(String followerUid) async {
    if (currentUserId == null) return;
    final meRef = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId);
    final himRef = FirebaseFirestore.instance
        .collection('users')
        .doc(followerUid);

    await meRef.update({
      'followers': FieldValue.arrayRemove([followerUid]),
    });
    await himRef.update({
      'following': FieldValue.arrayRemove([currentUserId]),
    });
  }

  Future<void> _unfollowUser(String targetUid) async {
    if (currentUserId == null) return;
    final meRef = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId);
    final himRef = FirebaseFirestore.instance
        .collection('users')
        .doc(targetUid);

    await meRef.update({
      'following': FieldValue.arrayRemove([targetUid]),
    });
    await himRef.update({
      'followers': FieldValue.arrayRemove([currentUserId]),
    });
  }

  Future<String> _getDisplayName(String uid) async {
    final d = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    return (d.data()?['displayName'] as String?) ?? 'Anonim';
  }

  // ---- Yardımcılar ----
  String timeAgo(DateTime date) {
    final i18n = I18n.read(context);
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return i18n.t("time_just_now");
    if (diff.inMinutes < 60)
      return i18n.t("time_minutes_ago", vars: {"minutes": "${diff.inMinutes}"});
    if (diff.inHours < 24)
      return i18n.t("time_hours_ago", vars: {"hours": "${diff.inHours}"});
    return i18n.t("time_days_ago", vars: {"days": "${diff.inDays}"});
  }

  Future<void> _showLikesDialog(
    BuildContext context,
    List<String> likedUids,
  ) async {
    final i18n = I18n.read(context); // ✅ read

    if (likedUids.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(i18n.t("no_likes_yet"))));
      return;
    }

    final docs = await Future.wait(
      likedUids.map(
        (u) => FirebaseFirestore.instance.collection('users').doc(u).get(),
      ),
    );
    final users = docs
        .map(
          (d) =>
              (d.data()?['displayName'] ?? i18n.t('common.anonymous'))
                  as String,
        )
        .toList();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          i18n.t("likes_title"),
          style: const TextStyle(color: _text),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: users.length,
            separatorBuilder: (_, __) => const Divider(color: _stroke),
            itemBuilder: (_, i) => ListTile(
              title: Text(users[i], style: const TextStyle(color: _text)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              i18n.t("close"),
              style: const TextStyle(color: _accent),
            ),
          ),
        ],
      ),
    );
  }

  void _showCommentsDialog(BuildContext context, String storyId) {
    final i18n = I18n.read(context); // ✅ read
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (context, setM) => Container(
          height: MediaQuery.of(context).size.height * 0.75,
          decoration: const BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: _stroke,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                title: Text(
                  i18n.t("comments_title"),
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
                        child: CircularProgressIndicator(color: _text),
                      );
                    }
                    final comments = List<Map<String, dynamic>>.from(
                      s.data!['comments'] ?? [],
                    );
                    if (comments.isEmpty) {
                      return Center(
                        child: Text(
                          i18n.t("no_comment_yet"),
                          style: const TextStyle(color: _muted),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      separatorBuilder: (_, __) =>
                          const Divider(color: _stroke),
                      itemCount: comments.length,
                      itemBuilder: (_, i) {
                        final c = comments[i];
                        final ts =
                            (c['timestamp'] as Timestamp?)?.toDate() ??
                            DateTime.now();
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            c['displayName'] ?? i18n.t('common.anonymous'),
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
                                c['text'] ?? '',
                                style: const TextStyle(color: _muted),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                timeAgo(ts),
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 11,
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
                                          'comments': FieldValue.arrayRemove([
                                            c,
                                          ]),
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
                          color: const Color(0xFF161A23),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _stroke),
                        ),
                        child: TextField(
                          controller: controller,
                          style: const TextStyle(color: _text),
                          decoration: InputDecoration(
                            hintText: i18n.t("write_a_comment"),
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
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () async {
                          final text = controller.text.trim();
                          if (text.isEmpty || currentUserId == null) return;
                          final userDoc = await FirebaseFirestore.instance
                              .collection('users')
                              .doc(currentUserId)
                              .get();
                          final displayName =
                              userDoc.data()?['displayName'] ??
                              i18n.t('common.anonymous');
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
                          controller.clear();
                        },
                        child: Ink(
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [_accent, Color(0xFF24C77A)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(
                              Icons.send,
                              color: Colors.black,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<Uint8List> compressImage(File file) async {
    final bytes = await FlutterImageCompress.compressWithFile(
      file.absolute.path,
      quality: 70,
      minWidth: 300,
      minHeight: 300,
      format: CompressFormat.jpeg,
    );
    return bytes!;
  }

  Future<void> _showUserListDialog(
    BuildContext context,
    List<String> uids,
    String title, {
    required bool isFollowersList,
  }) async {
    final i18n = I18n.read(context); // ✅ read

    if (uids.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.t("empty_list", vars: {"title": title}))),
      );
      return;
    }

    final docs = await Future.wait(
      uids.map(
        (u) => FirebaseFirestore.instance.collection('users').doc(u).get(),
      ),
    );

    final items = docs.map((d) {
      final m = d.data() as Map<String, dynamic>?;
      return {
        'uid': d.id,
        'displayName': m?['displayName'] ?? i18n.t('common.anonymous'),
        'profileImageBase64': m?['profileImageBase64'] as String?,
      };
    }).toList();

    final isMyProfile = (currentUserId == displayedUserId);

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(title, style: const TextStyle(color: _text)),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(color: _stroke),
            itemBuilder: (_, i) {
              final u = items[i];
              final uid = u['uid']!;
              final b64 = u['profileImageBase64'];
              final avatar = (b64 != null && b64.isNotEmpty)
                  ? CircleAvatar(
                      radius: 18,
                      backgroundImage: MemoryImage(base64Decode(b64)),
                    )
                  : const CircleAvatar(radius: 18, child: Icon(Icons.person));

              final canShowTrash = isMyProfile;

              return ListTile(
                leading: avatar,
                title: Text(
                  u['displayName']!,
                  style: const TextStyle(color: _text),
                ),
                trailing: canShowTrash
                    ? IconButton(
                        tooltip: isFollowersList
                            ? i18n.t('remove')
                            : i18n.t('unfollow'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.redAccent,
                        ),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (_) => AlertDialog(
                              backgroundColor: _card,
                              title: Text(
                                isFollowersList
                                    ? i18n.t('confirm_remove_follower_title')
                                    : i18n.t('confirm_unfollow_title'),
                                style: const TextStyle(
                                  color: _text,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              content: Text(
                                isFollowersList
                                    ? i18n.t(
                                        'confirm_remove_follower_desc',
                                        vars: {"name": u['displayName']!},
                                      )
                                    : i18n.t(
                                        'confirm_unfollow_desc',
                                        vars: {"name": u['displayName']!},
                                      ),
                                style: const TextStyle(color: _muted),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: Text(
                                    i18n.t('cancel'),
                                    style: const TextStyle(color: _muted),
                                  ),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFEB5757),
                                  ),
                                  onPressed: () => Navigator.pop(context, true),
                                  child: Text(
                                    isFollowersList
                                        ? i18n.t('remove')
                                        : i18n.t('unfollow'),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (ok != true) return;

                          try {
                            if (isFollowersList) {
                              await _removeFollower(uid);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      i18n.t(
                                        'removed_ok',
                                        vars: {"name": u['displayName']!},
                                      ),
                                    ),
                                  ),
                                );
                              }
                            } else {
                              await _unfollowUser(uid);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      i18n.t(
                                        'unfollowed_ok',
                                        vars: {"name": u['displayName']!},
                                      ),
                                    ),
                                  ),
                                );
                              }
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    i18n.t(
                                      'operation_failed',
                                      vars: {"error": e.toString()},
                                    ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      )
                    : null,
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AccountScreen(profileUserId: uid),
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
            child: Text(
              i18n.t("close"),
              style: const TextStyle(color: _accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserAvatar(String uid) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (_, s) {
        if (!s.hasData || !s.data!.exists) {
          return const CircleAvatar(radius: 16, child: Icon(Icons.person));
        }
        final m = s.data!.data() as Map<String, dynamic>;
        final b64 = m['profileImageBase64'];
        if (b64 != null && (b64 as String).isNotEmpty) {
          return CircleAvatar(
            radius: 16,
            backgroundImage: MemoryImage(base64Decode(b64)),
          );
        }
        return const CircleAvatar(radius: 16, child: Icon(Icons.person));
      },
    );
  }

  // Beğeni toggle + bildirim
  Future<void> _toggleLike(
    String storyId,
    List<String> likes, {
    required String storyOwnerUid,
  }) async {
    final ref = FirebaseFirestore.instance.collection('stories').doc(storyId);
    final isLiked = likes.contains(currentUserId);

    if (isLiked) {
      await ref.update({
        'likes': FieldValue.arrayRemove([currentUserId]),
      });
    } else {
      await ref.update({
        'likes': FieldValue.arrayUnion([currentUserId]),
      });

      if (currentUserId != null &&
          storyOwnerUid.isNotEmpty &&
          storyOwnerUid != currentUserId) {
        try {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(storyOwnerUid)
              .collection('notifications')
              .add({
                'type': 'like',
                'actorUid': currentUserId,
                'storyId': storyId,
                'createdAt': FieldValue.serverTimestamp(),
                'isRead': false,
              });
        } catch (e) {
          debugPrint('like notification error: $e');
        }
      }
    }
  }

  // ---- UI ----
  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Center(child: Text(i18n.t("not_logged_in")));

    currentUserId ??= user.uid;
    displayedUserId ??= currentUserId;

    if (displayedUserId == null) {
      return Center(child: Text(i18n.t("profile_load_failed")));
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_bgTop, _bgBot],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: Colors.transparent,
          title: Text(
            i18n.t("profile_title"),
            style: const TextStyle(color: _text, fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings_rounded, color: _text),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
              },
              tooltip: i18n.t("settings"),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            children: [
              // ---- Profil Başlığı Kartı ----
              FutureBuilder<DocumentSnapshot>(
                key: ValueKey(displayedUserId),
                future: FirebaseFirestore.instance
                    .collection('users')
                    .doc(displayedUserId)
                    .get(),
                builder: (_, s) {
                  if (s.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(color: _text),
                    );
                  }
                  if (!s.hasData || !s.data!.exists) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        i18n.t("user_not_found"),
                        style: const TextStyle(color: _muted),
                      ),
                    );
                  }
                  final d = s.data!.data() as Map<String, dynamic>;
                  final displayName =
                      d['displayName'] ?? i18n.t('common.anonymous');
                  final followers = List<String>.from(d['followers'] ?? []);
                  final following = List<String>.from(d['following'] ?? []);
                  final b64 = (d['profileImageBase64'] ?? '') as String;

                  final isMyProfile = (currentUserId == displayedUserId);
                  final heroTag = 'profile-photo-${displayedUserId!}';

                  return Container(
                    decoration: BoxDecoration(
                      color: _glass.withOpacity(0.60),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _stroke),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.35),
                          blurRadius: 18,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            // Avatar
                            GestureDetector(
                              onTap: () {
                                if (b64.isEmpty) return;
                                Navigator.of(context).push(
                                  PageRouteBuilder(
                                    opaque: true,
                                    barrierColor: Colors.black,
                                    pageBuilder: (_, __, ___) =>
                                        _FullScreenPhoto(
                                          imageProvider: MemoryImage(
                                            base64Decode(b64),
                                          ),
                                          heroTag: heroTag,
                                        ),
                                  ),
                                );
                              },
                              onLongPress: isMyProfile
                                  ? () async {
                                      await _pickAndUploadImage(
                                        displayedUserId!,
                                      );
                                      if (mounted) setState(() {});
                                    }
                                  : null,
                              child: Hero(
                                tag: heroTag,
                                child: CircleAvatar(
                                  radius: 42,
                                  backgroundImage: b64.isNotEmpty
                                      ? MemoryImage(base64Decode(b64))
                                      : null,
                                  backgroundColor: const Color(0xFF161A23),
                                  child: b64.isEmpty
                                      ? const Icon(
                                          Icons.person,
                                          color: Colors.white,
                                          size: 40,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _text,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _StatChip(
                                        label: i18n.t("followers"),
                                        value: followers.length,
                                        onTap: () => _showUserListDialog(
                                          context,
                                          followers,
                                          i18n.t('followers'),
                                          isFollowersList: true,
                                        ),
                                      ),
                                      _StatChip(
                                        label: i18n.t("following"),
                                        value: following.length,
                                        onTap: () => _showUserListDialog(
                                          context,
                                          following,
                                          i18n.t('following'),
                                          isFollowersList: false,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (isMyProfile)
                              OutlinedButton.icon(
                                onPressed: () =>
                                    showEditProfileDialog(displayedUserId!),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _text,
                                  side: const BorderSide(color: _stroke),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                ),
                                icon: const Icon(Icons.edit_rounded, size: 18),
                                label: Text(
                                  i18n.t("edit"),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            else
                              FilledButton.icon(
                                onPressed: _toggleFollow,
                                style: FilledButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                ),
                                icon: Icon(
                                  isFollowing
                                      ? Icons.check_rounded
                                      : Icons.person_add_alt_1_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  isFollowing
                                      ? i18n.t("following_you")
                                      : i18n.t("follow"),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),

                        // Mesaj Gönder
                        if (!isMyProfile) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.icon(
                              onPressed: () {
                                if (displayedUserId == null) return;
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      otherUserId: displayedUserId!,
                                    ),
                                  ),
                                );
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white.withOpacity(0.10),
                                foregroundColor: _text,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                side: const BorderSide(color: _stroke),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                minimumSize: const Size(0, 36),
                              ),
                              icon: const Icon(
                                Icons.chat_bubble_rounded,
                                size: 18,
                              ),
                              label: Text(
                                i18n.t("send_message"),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                        // ---- Sekme Çubuğu ----
                        if (isMyProfile) ...[
                          const SizedBox(height: 12),
                          Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.03),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _stroke),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _Segment(
                                    label: i18n.t("tab_shared"),
                                    selected: _selectedTab == 0,
                                    onTap: () =>
                                        setState(() => _selectedTab = 0),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _Segment(
                                    label: i18n.t("tab_liked"),
                                    selected: _selectedTab == 1,
                                    onTap: () =>
                                        setState(() => _selectedTab = 1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),

              // ---- İçerik listeleri ----
              _selectedTab == 0
                  ? _buildSharedStoriesList()
                  : _buildLikedStoriesList(),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Paylaşılan Hikayeler ----
  Widget _buildSharedStoriesList() {
    final i18n = I18n.of(context);
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('stories')
          .where('uid', isEqualTo: displayedUserId)
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (_, s) {
        if (s.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: CircularProgressIndicator(color: _text),
          );
        }
        if (s.hasError) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              i18n.t('stories_load_error', vars: {"error": s.error.toString()}),
              style: const TextStyle(color: Colors.redAccent),
            ),
          );
        }
        if (!s.hasData || s.data!.docs.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              i18n.t("no_shared_story"),
              style: const TextStyle(color: _muted),
            ),
          );
        }

        final items = s.data!.docs;
        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final doc = items[i];
            final m = doc.data() as Map<String, dynamic>;
            final storyId = doc.id;
            final content = m['content'] ?? '';
            final category = m['category'] ?? i18n.t('category_general');
            final emoji = storyCategories[category] ?? '';
            final ts =
                (m['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
            final likes = List<String>.from(m['likes'] ?? []);
            final comments = List<Map<String, dynamic>>.from(
              m['comments'] ?? [],
            );
            final imageUrl = (m['imageUrl'] ?? '').toString();

            return _StoryCard(
              category: category,
              emoji: emoji,
              timestamp: ts,
              avatar: _buildUserAvatar(displayedUserId!),
              content: content,
              likes: likes.length,
              comments: comments.length,
              isLiked: likes.contains(currentUserId),
              onLike: () => _toggleLike(
                storyId,
                likes,
                storyOwnerUid: displayedUserId!, // SAHİP UID
              ),
              onComments: () => _showCommentsDialog(context, storyId),
              trailingMenu: (displayedUserId == currentUserId)
                  ? PopupMenuButton<String>(
                      color: _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      onSelected: (v) async {
                        if (v == 'edit') {
                          await editStory(storyId, content);
                        } else if (v == 'delete') {
                          await deleteStory(storyId);
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(
                            i18n.t('edit'),
                            style: const TextStyle(color: _text),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            i18n.t('remove'),
                            style: const TextStyle(color: _text),
                          ),
                        ),
                      ],
                      icon: const Icon(Icons.more_horiz, color: _muted),
                    )
                  : null,
              imageUrl: imageUrl, // ✅
            );
          },
        );
      },
    );
  }

  // ---- Beğenilen Hikayeler ----
  Widget _buildLikedStoriesList() {
    final i18n = I18n.of(context);

    if (currentUserId == null) {
      return Center(
        child: Text(
          i18n.t("need_login_for_liked"),
          style: const TextStyle(color: _muted),
        ),
      );
    }
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('stories')
          .where('likes', arrayContains: currentUserId)
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (_, s) {
        if (s.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: CircularProgressIndicator(color: _text),
          );
        }
        if (s.hasError) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              i18n.t('stories_load_error', vars: {"error": s.error.toString()}),
              style: const TextStyle(color: Colors.redAccent),
            ),
          );
        }
        if (!s.hasData || s.data!.docs.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              i18n.t("no_liked_story"),
              style: const TextStyle(color: _muted),
            ),
          );
        }

        final items = s.data!.docs;
        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final doc = items[i];
            final m = doc.data() as Map<String, dynamic>;
            final storyId = doc.id;

            final content = m['content'] ?? '';
            final category = m['category'] ?? i18n.t('category_general');
            final emoji = storyCategories[category] ?? '';
            final ts =
                (m['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
            final likes = List<String>.from(m['likes'] ?? []);
            final comments = List<Map<String, dynamic>>.from(
              m['comments'] ?? [],
            );
            final authorUid = (m['uid'] ?? '') as String;
            final imageUrl = (m['imageUrl'] ?? '').toString();

            return _StoryCard(
              category: category,
              emoji: emoji,
              timestamp: ts,
              avatar: authorUid.isNotEmpty
                  ? _buildUserAvatar(authorUid)
                  : const CircleAvatar(radius: 16, child: Icon(Icons.person)),
              content: content,
              likes: likes.length,
              comments: comments.length,
              isLiked: likes.contains(currentUserId),
              onLike: () => _toggleLike(
                storyId,
                likes,
                storyOwnerUid: authorUid, // SAHİP UID
              ),
              onComments: () => _showCommentsDialog(context, storyId),
              imageUrl: imageUrl, // ✅
            );
          },
        );
      },
    );
  }

  // ---- İç bileşenler ----
  Future<void> editStory(String docId, String currentContent) async {
    final i18n = I18n.read(context);
    final controller = TextEditingController(text: currentContent);
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(i18n.t("edit_story"), style: const TextStyle(color: _text)),
        content: TextField(
          controller: controller,
          maxLines: null,
          style: const TextStyle(color: _text),
          decoration: InputDecoration(
            hintText: i18n.t("edit_story_hint"),
            hintStyle: const TextStyle(color: _muted),
            filled: true,
            fillColor: const Color(0xFF161A23),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _stroke),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              i18n.t("cancel"),
              style: const TextStyle(color: _muted),
            ),
          ),
          TextButton(
            onPressed: () async {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                await FirebaseFirestore.instance
                    .collection('stories')
                    .doc(docId)
                    .update({'content': text});
                if (!mounted) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(i18n.t("story_updated"))),
                );
              }
            },
            child: Text(
              i18n.t("save"),
              style: const TextStyle(
                color: _accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> deleteStory(String docId) async {
    final i18n = I18n.read(context);
    await FirebaseFirestore.instance.collection('stories').doc(docId).delete();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(i18n.t("story_deleted"))));
  }

  Future<void> showEditProfileDialog(String uid) async {
    final i18n = I18n.read(context);
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final data = doc.data();
    final displayNameController = TextEditingController(
      text: data?['displayName'] ?? '',
    );

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          i18n.t("edit_profile"),
          style: const TextStyle(color: _text),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () async {
                await _pickAndUploadImage(uid);
                if (mounted) setState(() {});
              },
              child: CircleAvatar(
                radius: 46,
                backgroundImage:
                    (data?['profileImageBase64'] ?? '').toString().isNotEmpty
                    ? MemoryImage(base64Decode(data!['profileImageBase64']))
                    : null,
                backgroundColor: const Color(0xFF161A23),
                child: ((data?['profileImageBase64'] ?? '').toString().isEmpty)
                    ? const Icon(Icons.person, size: 44, color: Colors.white)
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: displayNameController,
              style: const TextStyle(color: _text),
              decoration: InputDecoration(
                labelText: i18n.t("nickname"),
                labelStyle: const TextStyle(color: _muted),
                filled: true,
                fillColor: const Color(0xFF161A23),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _stroke),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _stroke),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _accent),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              i18n.t("cancel"),
              style: const TextStyle(color: _muted),
            ),
          ),
          TextButton(
            onPressed: () async {
              final name = displayNameController.text.trim();
              if (name.isNotEmpty) {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .update({'displayName': name});
              }
              if (!mounted) return;
              Navigator.pop(context);
              setState(() {});
            },
            child: Text(
              i18n.t("save"),
              style: const TextStyle(
                color: _accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==== Küçük bileşenler ====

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
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 36,
      decoration: BoxDecoration(
        color: selected
            ? _AccountScreenState._accent.withOpacity(0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected
              ? _AccountScreenState._accent
              : _AccountScreenState._stroke,
          width: selected ? 1.2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? _AccountScreenState._accent : Colors.white70,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final int value;
  final VoidCallback onTap;
  const _StatChip({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _AccountScreenState._stroke),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "$value",
              style: const TextStyle(
                color: _AccountScreenState._text,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(color: _AccountScreenState._muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoryCard extends StatelessWidget {
  final String category;
  final String emoji;
  final DateTime timestamp;
  final Widget avatar;
  final String content;
  final int likes;
  final int comments;
  final bool isLiked;
  final VoidCallback onLike;
  final VoidCallback onComments;
  final Widget? trailingMenu;
  final String? imageUrl; // NEW

  const _StoryCard({
    super.key,
    required this.category,
    required this.emoji,
    required this.timestamp,
    required this.avatar,
    required this.content,
    required this.likes,
    required this.comments,
    required this.isLiked,
    required this.onLike,
    required this.onComments,
    this.trailingMenu,
    this.imageUrl, // NEW
  });

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);

    String _timeAgoLocalized(DateTime date) {
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 1) return i18n.t("time_just_now");
      if (diff.inMinutes < 60)
        return i18n.t(
          "time_minutes_ago",
          vars: {"minutes": "${diff.inMinutes}"},
        );
      if (diff.inHours < 24)
        return i18n.t("time_hours_ago", vars: {"hours": "${diff.inHours}"});
      return i18n.t("time_days_ago", vars: {"days": "${diff.inDays}"});
    }

    final validImage = (imageUrl != null && imageUrl!.trim().startsWith('http'))
        ? imageUrl!.trim()
        : '';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _AccountScreenState._stroke),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 16,
            offset: const Offset(0, 10),
          ),
        ],
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_AccountScreenState._card, Color(0xFF222A38)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Üst şerit
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.16)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(emoji, style: const TextStyle(fontSize: 13)),
                      const SizedBox(width: 6),
                      Text(
                        category.toUpperCase(),
                        style: const TextStyle(
                          color: _AccountScreenState._text,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    avatar,
                    const SizedBox(width: 8),
                    Text(
                      _timeAgoLocalized(timestamp),
                      style: const TextStyle(
                        color: _AccountScreenState._muted,
                        fontSize: 11,
                      ),
                    ),
                    if (trailingMenu != null) ...[
                      const SizedBox(width: 6),
                      trailingMenu!,
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Metin içerik
            Text(
              content,
              style: const TextStyle(
                color: _AccountScreenState._text,
                fontSize: 16,
                height: 1.5,
              ),
            ),

            // Görsel (varsa)
            if (validImage.isNotEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  validImage,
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
                        border: Border.all(color: _AccountScreenState._stroke),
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
            ],

            const SizedBox(height: 12),
            Row(
              children: [
                _chipIcon(
                  icon: isLiked ? Icons.favorite : Icons.favorite_border,
                  color: Colors.redAccent,
                  label: "$likes",
                  onTap: onLike,
                ),
                const SizedBox(width: 10),
                _chipIcon(
                  icon: Icons.mode_comment_outlined,
                  color: const Color(0xFFF5C04F),
                  label: "$comments",
                  onTap: onComments,
                ),
                const Spacer(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chipIcon({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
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
                color: _AccountScreenState._text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenPhoto extends StatelessWidget {
  final ImageProvider imageProvider;
  final String heroTag;
  const _FullScreenPhoto({required this.imageProvider, required this.heroTag});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Hero(
                  tag: heroTag,
                  child: InteractiveViewer(
                    minScale: 0.6,
                    maxScale: 4.0,
                    child: Image(image: imageProvider, fit: BoxFit.contain),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
