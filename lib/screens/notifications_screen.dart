import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:fisilti/i18n/i18n.dart'; // ✅ i18n

// ---- Global tema sabitleri ----
const kBg = Color(0xFF0A0F17);
const kCard = Color(0xFF1F2633);
const kStroke = Color(0xFF2C3442);
const kText = Colors.white;
const kMuted = Colors.white70;
const kAccent = Color(0xFF39E58C);
const kBlueDot = Color(0xFF3D7BFF);

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final String uid;
  Set<String> _myFollowing = {};

  @override
  void initState() {
    super.initState();
    final u = FirebaseAuth.instance.currentUser;
    uid = u?.uid ?? '';
    _loadFollowing();
  }

  Future<void> _loadFollowing() async {
    if (uid.isEmpty) return;
    final d = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    setState(() {
      _myFollowing = Set<String>.from(d.data()?['following'] ?? []);
    });
  }

  // ---------- SİLME YARDIMCILARI ----------
  Future<bool> _confirmDeleteSingle(BuildContext context) async {
    final i18n = I18n.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            title: Text(
              i18n.t('notifications.deleteOneTitle'),
              style: const TextStyle(color: kText),
            ),
            content: Text(
              i18n.t('notifications.deleteOneContent'),
              style: const TextStyle(color: kMuted),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(
                  i18n.t('common.cancel'),
                  style: const TextStyle(color: kMuted),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEB5757),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(i18n.t('common.delete')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _deleteNotification(
    QueryDocumentSnapshot doc, {
    bool showUndo = true,
  }) async {
    final i18n = I18n.of(context);
    final data = doc.data() as Map<String, dynamic>;
    await doc.reference.delete();

    if (!mounted || !showUndo) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(i18n.t('notifications.deleted')),
        action: SnackBarAction(
          label: i18n.t('common.undo'),
          onPressed: () async {
            await doc.reference.set(data);
          },
        ),
      ),
    );
  }

  Future<void> _deleteAll({required bool onlyRead}) async {
    final i18n = I18n.of(context);
    final q = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notifications')
        .get();

    final toDelete = q.docs.where((d) {
      if (!onlyRead) return true;
      final m = d.data();
      return m['isRead'] == true;
    }).toList();

    if (toDelete.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            onlyRead
                ? i18n.t('notifications.noReadToDelete')
                : i18n.t('notifications.noToDelete'),
          ),
        ),
      );
      return;
    }

    final ok =
        await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            title: Text(
              onlyRead
                  ? i18n.t('notifications.deleteReadTitle')
                  : i18n.t('notifications.deleteAllTitle'),
              style: const TextStyle(color: kText),
            ),
            content: Text(
              onlyRead
                  ? i18n.t(
                      'notifications.deleteReadContent',
                      vars: {'n': '${toDelete.length}'},
                    )
                  : i18n.t(
                      'notifications.deleteAllContent',
                      vars: {'n': '${toDelete.length}'},
                    ),
              style: const TextStyle(color: kMuted),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(
                  i18n.t('common.cancel'),
                  style: const TextStyle(color: kMuted),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEB5757),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(i18n.t('common.delete')),
              ),
            ],
          ),
        ) ??
        false;

    if (!ok) return;

    final fs = FirebaseFirestore.instance;
    final batch = fs.batch();
    for (final d in toDelete) {
      batch.delete(d.reference);
    }
    await batch.commit();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          onlyRead
              ? i18n.t('notifications.readDeleted')
              : i18n.t('notifications.allDeleted'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);
    if (uid.isEmpty) {
      return Scaffold(
        body: Center(child: Text(i18n.t('snack.loginRequired.profile'))),
      );
    }

    final notifQ = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notifications')
        .orderBy('createdAt', descending: true);

    final requestsQ = FirebaseFirestore.instance
        .collection('follow_requests')
        .where('toUid', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .orderBy('createdAt', descending: true);

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          i18n.t('notifications.title'),
          style: const TextStyle(color: kText),
        ),
        actions: [
          PopupMenuButton<String>(
            color: kCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            icon: const Icon(Icons.more_horiz, color: kText),
            onSelected: (v) {
              if (v == 'del_read') _deleteAll(onlyRead: true);
              if (v == 'del_all') _deleteAll(onlyRead: false);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'del_read',
                child: Text(
                  i18n.t('notifications.menu.deleteRead'),
                  style: const TextStyle(color: kText),
                ),
              ),
              PopupMenuItem(
                value: 'del_all',
                child: Text(
                  i18n.t('notifications.menu.deleteAll'),
                  style: const TextStyle(color: kText),
                ),
              ),
            ],
          ),
        ],
      ),
      // ... (geri kalan kodda sadece metinler aynı şekilde i18n.t ile değiştirilecek)
      body: StreamBuilder<QuerySnapshot>(
        stream: notifQ.snapshots(),
        builder: (_, ns) {
          final notifDocs = ns.data?.docs ?? [];
          // ✅ SADECE beğeni & yorum
          final visibleDocs = notifDocs.where((d) {
            final t = ((d.data() as Map<String, dynamic>)['type'] ?? '')
                .toString();
            return t == 'like' || t == 'comment';
          }).toList();
          // açılışta okundu işaretle
          if (notifDocs.isNotEmpty) _markAllRead(uid, notifDocs);

          // gruplama
          final now = DateTime.now();
          final last7 = <QueryDocumentSnapshot>[];
          final last30 = <QueryDocumentSnapshot>[];
          final older = <QueryDocumentSnapshot>[];

          for (final d in visibleDocs) {
            final m = d.data() as Map<String, dynamic>;
            final ts =
                (m['createdAt'] as Timestamp?)?.toDate() ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final diff = now.difference(ts).inDays;
            if (diff <= 7) {
              last7.add(d);
            } else if (diff <= 30) {
              last30.add(d);
            } else {
              older.add(d);
            }
          }

          return StreamBuilder<QuerySnapshot>(
            stream: requestsQ.snapshots(),
            builder: (_, rs) {
              final i18n = I18n.of(context); // 👈 dil seçimini dinler
              final reqDocs = rs.data?.docs ?? [];

              if ((notifDocs.isEmpty) && (reqDocs.isEmpty)) {
                return Center(
                  child: Text(
                    i18n.t('notifications.empty'),
                    style: const TextStyle(color: kMuted),
                  ),
                );
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                children: [
                  if (reqDocs.isNotEmpty)
                    _FollowRequestsCard(
                      requests: reqDocs.take(3).toList(),
                      totalCount: reqDocs.length,
                      onChanged: () {},
                    ),
                  if (last7.isNotEmpty) ...[
                    _SectionHeader(i18n.t('notifications.section.last7')),
                    ...last7.map(_buildItem),
                    const SizedBox(height: 8),
                  ],
                  if (last30.isNotEmpty) ...[
                    _SectionHeader(i18n.t('notifications.section.last30')),
                    ...last30.map(_buildItem),
                    const SizedBox(height: 8),
                  ],
                  if (older.isNotEmpty) ...[
                    _SectionHeader(i18n.t('notifications.section.older')),
                    ...older.map(_buildItem),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildItem(QueryDocumentSnapshot d) {
    final m = d.data() as Map<String, dynamic>;
    final type = (m['type'] ?? '').toString(); // like | comment
    final actorUid = (m['actorUid'] ?? '').toString();
    final isRead = m['isRead'] == true;
    final storyId = (m['storyId'] ?? '').toString();
    final extraText = (m['extraText'] ?? '')
        .toString(); // yorum metni gelebilir

    // Başlık / alt başlık
    final baseTitle = type == 'like'
        ? 'hikayeni beğendi'
        : 'hikayene yorum yaptı';
    final sub = type == 'comment'
        ? (extraText.isNotEmpty ? extraText : 'Yeni bir yorum var 💬')
        : 'Kalp bıraktı 💚';

    final trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isRead ? Icons.done_all : Icons.check,
          size: 18,
          color: isRead ? Colors.white38 : Colors.white54,
        ),
        const SizedBox(width: 6),
        IconButton(
          tooltip: 'Sil',
          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
          onPressed: () async {
            final ok = await _confirmDeleteSingle(context);
            if (ok) await _deleteNotification(d);
          },
        ),
      ],
    );

    // ————— Satır gövdesi
    final tile = Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kStroke),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: Stack(
          children: [
            _Avatar(uid: actorUid),
            if (!isRead)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: kBlueDot,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
        title: FutureBuilder<DocumentSnapshot>(
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(actorUid)
              .get(),
          builder: (_, us) {
            var name = 'Kullanıcı';
            if (us.hasData && us.data!.exists) {
              name =
                  (us.data!.data() as Map<String, dynamic>)['displayName'] ??
                  'Kullanıcı';
            }
            return Text(
              '$name $baseTitle',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kText, fontWeight: FontWeight.w700),
            );
          },
        ),

        // ⬇️ Alt satır: önce yorum/kalp metni; altında hikaye özeti/thumbnail
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sub, style: const TextStyle(color: kMuted)),
            const SizedBox(height: 6),
            if (storyId.isNotEmpty)
              FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('stories')
                    .doc(storyId)
                    .get(),
                builder: (_, ss) {
                  if (ss.connectionState == ConnectionState.waiting) {
                    return const SizedBox(
                      height: 18,
                      child: LinearProgressIndicator(minHeight: 2),
                    );
                  }
                  if (!ss.hasData || !ss.data!.exists) {
                    return const Text(
                      'Hikaye bulunamadı',
                      style: TextStyle(color: Colors.white54),
                    );
                  }
                  final s = ss.data!.data() as Map<String, dynamic>;
                  final img = (s['imageUrl'] ?? '').toString().trim();
                  final content = (s['content'] ?? '').toString();

                  return Row(
                    children: [
                      if (img.startsWith('http')) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            img,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 48,
                              height: 48,
                              color: const Color(0xFF161A23),
                              child: const Icon(
                                Icons.broken_image,
                                color: Colors.white38,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          content.isNotEmpty ? content : 'Hikaye',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
        trailing: trailing,
        onLongPress: () async {
          final ok = await _confirmDeleteSingle(context);
          if (ok) await _deleteNotification(d);
        },
      ),
    );

    return Dismissible(
      key: ValueKey(d.id),
      direction: DismissDirection.endToStart,
      background: const SizedBox.shrink(),
      secondaryBackground: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0x33EB5757),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x55EB5757)),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: const Icon(Icons.delete_outline, color: Colors.redAccent),
      ),
      confirmDismiss: (_) => _confirmDeleteSingle(context),
      onDismissed: (_) => _deleteNotification(d, showUndo: true),
      child: tile,
    );
  }

  static String _titleFor(String t) {
    switch (t) {
      case 'follow':
        return 'seni takip etti';
      case 'follow_accept':
        return 'takip isteğini kabul etti';
      case 'like':
        return 'hikayeni beğendi';
      case 'comment':
        return 'hikayene yorum yaptı';
      default:
        return 'bir şey yaptı';
    }
  }

  static String _subtitleFor(String t) {
    switch (t) {
      case 'follow':
        return 'Geri takip etmek ister misin?';
      case 'follow_accept':
        return 'Artık birbirinizi takip ediyorsunuz.';
      case 'like':
        return 'Kalp bıraktı 💚';
      case 'comment':
        return 'Yeni bir yorum var 💬';
      default:
        return '';
    }
  }

  static Future<void> _markAllRead(
    String uid,
    List<QueryDocumentSnapshot> docs,
  ) async {
    final fs = FirebaseFirestore.instance;
    final batch = fs.batch();
    for (final d in docs) {
      final m = d.data() as Map<String, dynamic>;
      if (m['isRead'] == true) continue;
      batch.update(d.reference, {
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      });
    }
    if (docs.isNotEmpty) await batch.commit();
  }
}

// ====== Takip İstekleri Kartı ======
class _FollowRequestsCard extends StatelessWidget {
  final List<QueryDocumentSnapshot> requests;
  final int totalCount;
  final VoidCallback onChanged;
  const _FollowRequestsCard({
    required this.requests,
    required this.totalCount,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: kCard,
        border: Border.all(color: kStroke),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Takip İstekleri',
                style: TextStyle(color: kText, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$totalCount',
                  style: const TextStyle(color: kText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...requests.map((d) {
            final m = d.data() as Map<String, dynamic>;
            final from = (m['fromUid'] ?? '').toString();
            return _FollowRequestRow(
              doc: d,
              fromUid: from,
              onChanged: onChanged,
            );
          }).toList(),
        ],
      ),
    );
  }
}

class _FollowRequestRow extends StatefulWidget {
  final QueryDocumentSnapshot doc;
  final String fromUid;
  final VoidCallback onChanged;
  const _FollowRequestRow({
    required this.doc,
    required this.fromUid,
    required this.onChanged,
  });

  @override
  State<_FollowRequestRow> createState() => _FollowRequestRowState();
}

class _FollowRequestRowState extends State<_FollowRequestRow> {
  bool _working = false;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: _Avatar(uid: widget.fromUid),
      title: FutureBuilder<DocumentSnapshot>(
        future: FirebaseFirestore.instance
            .collection('users')
            .doc(widget.fromUid)
            .get(),
        builder: (_, s) {
          var name = 'Kullanıcı';
          if (s.hasData && s.data!.exists) {
            name =
                (s.data!.data() as Map<String, dynamic>)['displayName'] ??
                'Kullanıcı';
          }
          return Text(
            '$name seni takip etmek istiyor',
            style: const TextStyle(color: kText, fontWeight: FontWeight.w600),
          );
        },
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PillBtn(
            label: 'Onayla',
            color: Colors.white,
            bg: const Color(0xFF3D7BFF),
            loading: _working,
            onTap: _working ? null : _accept,
          ),
          const SizedBox(width: 8),
          _PillBtn(
            label: 'Sil',
            color: Colors.white,
            bg: Colors.white10,
            loading: _working,
            onTap: _working ? null : _reject,
          ),
        ],
      ),
    );
  }

  Future<void> _accept() async {
    setState(() => _working = true);
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null) return;
    final fs = FirebaseFirestore.instance;
    final from = widget.fromUid;

    try {
      await fs.runTransaction((tx) async {
        final meRef = fs.collection('users').doc(me);
        final fromRef = fs.collection('users').doc(from);

        tx.update(meRef, {
          'followers': FieldValue.arrayUnion([from]),
        });
        tx.update(fromRef, {
          'following': FieldValue.arrayUnion([me]),
        });
        tx.update(widget.doc.reference, {'status': 'accepted'});
      });

      await fs.collection('users').doc(from).collection('notifications').add({
        'type': 'follow_accept',
        'actorUid': me,
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      widget.onChanged();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _reject() async {
    setState(() => _working = true);
    final fs = FirebaseFirestore.instance;
    try {
      await widget.doc.reference.update({'status': 'rejected'});
      widget.onChanged();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }
}

// ====== Küçük Parçalar ======
class _Avatar extends StatelessWidget {
  final String uid;
  const _Avatar({required this.uid});
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
      builder: (_, s) {
        if (!s.hasData || !s.data!.exists) {
          return const CircleAvatar(radius: 22, child: Icon(Icons.person));
        }
        final m = s.data!.data() as Map<String, dynamic>;
        final b64 = (m['profileImageBase64'] ?? '') as String;
        if (b64.isEmpty) {
          return const CircleAvatar(radius: 22, child: Icon(Icons.person));
        }
        return CircleAvatar(
          radius: 22,
          backgroundImage: MemoryImage(base64Decode(b64)),
        );
      },
    );
  }
}

class _FollowBackButton extends StatefulWidget {
  final String targetUid;
  final bool alreadyFollowing;
  final VoidCallback onFollowed;
  const _FollowBackButton({
    required this.targetUid,
    required this.alreadyFollowing,
    required this.onFollowed,
  });

  @override
  State<_FollowBackButton> createState() => _FollowBackButtonState();
}

class _FollowBackButtonState extends State<_FollowBackButton> {
  bool _loading = false;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    if (widget.alreadyFollowing || _done) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'Takiptesin',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }
    return ElevatedButton(
      onPressed: _loading ? null : _followBack,
      style: ElevatedButton.styleFrom(
        backgroundColor: kAccent,
        foregroundColor: Colors.black,
        minimumSize: const Size(90, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: _loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.black,
              ),
            )
          : const Text('Geri takip et'),
    );
  }

  Future<void> _followBack() async {
    setState(() => _loading = true);
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null) return;
    final fs = FirebaseFirestore.instance;
    try {
      await fs.collection('users').doc(me).set({
        'following': FieldValue.arrayUnion([widget.targetUid]),
      }, SetOptions(merge: true));

      await fs
          .collection('users')
          .doc(widget.targetUid)
          .collection('notifications')
          .add({
            'type': 'follow',
            'actorUid': me,
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
          });

      widget.onFollowed();
      setState(() => _done = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
      child: Text(
        text,
        style: const TextStyle(
          color: kMuted,
          fontWeight: FontWeight.w800,
          letterSpacing: .2,
        ),
      ),
    );
  }
}

class _PillBtn extends StatelessWidget {
  final String label;
  final Color bg;
  final Color color;
  final bool loading;
  final VoidCallback? onTap;
  const _PillBtn({
    required this.label,
    required this.bg,
    required this.color,
    required this.loading,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: loading ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: loading
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label, style: TextStyle(color: color)),
      ),
    );
  }
}
