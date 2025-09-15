// lib/screens/inbox_screen.dart
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fisilti/i18n/i18n.dart'; // ✅ i18n
import 'chat_screen.dart';
import 'user_search_screen.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? _currentUserId;

  final TextEditingController _searchController = TextEditingController();
  String _searchText = "";

  // --- UI Colors (diğer sayfalarla uyumlu) ---
  static const _bg1 = Color(0xFF0B1220);
  static const _bg2 = Color(0xFF0F172A);
  static const _card = Color(0xFF1E293B);
  static const _cardStroke = Color(0x22FFFFFF);
  static const _text = Colors.white;
  static const _muted = Colors.white70;
  static const _muted2 = Colors.white54;
  static const _accent = Color(0xFF22C55E);
  static const _danger = Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _currentUserId = _auth.currentUser?.uid;

    _searchController.addListener(() {
      setState(() => _searchText = _searchController.text);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---- Data helpers ----
  Future<String> _getUserDisplayName(String userId) async {
    final i18n = I18n.read(context); // 🔁 of -> read
    if (userId.isEmpty) return i18n.t('inbox.username.unknown');
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      if (userDoc.exists) {
        return userDoc.data()?['displayName'] ??
            i18n.t('inbox.username.unknown');
      }
    } catch (e) {
      debugPrint("Kullanıcı displayName çekerken hata: $e");
    }
    return i18n.t('inbox.username.unknown');
  }

  Future<Widget> _getUserAvatar(String userId) async {
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      if (userDoc.exists) {
        final base64Image = userDoc.data()?['profileImageBase64'];
        if (base64Image != null && base64Image.isNotEmpty) {
          return CircleAvatar(
            radius: 24,
            backgroundImage: MemoryImage(base64Decode(base64Image)),
          );
        }
      }
    } catch (e) {
      debugPrint("Kullanıcı avatarı çekerken hata: $e");
    }
    return const CircleAvatar(
      radius: 24,
      backgroundColor: Color(0xFF111827),
      child: Icon(Icons.person, color: Colors.white70),
    );
  }

  void _markMessagesAsRead(String chatId) {
    if (_currentUserId == null) return;
    _firestore
        .collection('conversations')
        .doc(chatId)
        .update({'unreadCounts.$_currentUserId': 0})
        .catchError((e) {
          debugPrint("Mesajları okundu işaretlerken hata: $e");
        });
  }

  // --- Sohbet silme / gizleme yardımcıları ---
  Future<void> _hideConversation(String chatId) async {
    if (_currentUserId == null) return;
    await _firestore.collection('conversations').doc(chatId).set({
      'hiddenFor': FieldValue.arrayUnion([_currentUserId]),
    }, SetOptions(merge: true));
  }

  Future<void> _unhideConversation(String chatId) async {
    if (_currentUserId == null) return;
    await _firestore.collection('conversations').doc(chatId).set({
      'hiddenFor': FieldValue.arrayRemove([_currentUserId]),
    }, SetOptions(merge: true));
  }

  Future<void> _deleteConversationForEveryone(String chatId) async {
    // alt koleksiyon (messages) silinmeli
    final messagesRef = _firestore
        .collection('conversations')
        .doc(chatId)
        .collection('messages');

    final msgs = await messagesRef.get();
    // 400'lük batch'lerle sil
    for (int i = 0; i < msgs.docs.length; i += 400) {
      final batch = _firestore.batch();
      final slice = msgs.docs.skip(i).take(400);
      for (final d in slice) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
    // konuşma dokümanını da sil
    await _firestore.collection('conversations').doc(chatId).delete();
  }

  Future<void> _showChatActions({
    required String chatId,
    required bool canDeleteForEveryone,
  }) async {
    final i18n = I18n.read(context); // 🔁 of -> read
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16202C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(
                Icons.visibility_off_outlined,
                color: Colors.white,
              ),
              title: Text(
                i18n.t('inbox.action.hide'),
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () async {
                Navigator.pop(context);
                await _hideConversation(chatId);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(i18n.t('inbox.snack.hidden')),
                    action: SnackBarAction(
                      label: i18n.t('common.undo'),
                      onPressed: () => _unhideConversation(chatId),
                    ),
                  ),
                );
              },
            ),
            if (canDeleteForEveryone)
              ListTile(
                leading: const Icon(Icons.delete_forever, color: _danger),
                title: Text(
                  i18n.t('inbox.action.deleteForAll'),
                  style: const TextStyle(color: _danger),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) => AlertDialog(
                      backgroundColor: _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      title: Text(
                        i18n.t('inbox.dialog.delete.title'),
                        style: const TextStyle(color: _text),
                      ),
                      content: Text(
                        i18n.t('inbox.dialog.delete.content'),
                        style: const TextStyle(color: _muted),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(
                            i18n.t('common.cancel'),
                            style: const TextStyle(color: _muted),
                          ),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _danger,
                          ),
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(i18n.t('common.delete')),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await _deleteConversationForEveryone(chatId);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(i18n.t('inbox.snack.deleted'))),
                    );
                  }
                },
              ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                i18n.t('common.cancel'),
                style: const TextStyle(color: Colors.white70),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ---- Time label helper ----
  String _formatTime(DateTime? ts) {
    if (ts == null) return '';
    final i18n = I18n.read(context); // 🔁 of -> read
    final now = DateTime.now();
    final diff = now.difference(ts);
    final locale = Localizations.localeOf(context).toString();

    if (diff.inDays == 0) return DateFormat.Hm(locale).format(ts);
    if (diff.inDays == 1) {
      final hm = DateFormat.Hm(locale).format(ts);
      return i18n.t('chat.date.yesterday', vars: {'time': hm});
    }
    if (diff.inDays < 7) return DateFormat.E(locale).format(ts);
    return DateFormat('dd/MM/yyyy', locale).format(ts);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);

    if (_currentUserId == null) {
      return Scaffold(
        backgroundColor: _bg2,
        body: Center(
          child: Text(
            i18n.t('inbox.error.noSession'),
            style: const TextStyle(color: _text),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _bg2,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: _bg2,
        centerTitle: true,
        title: Text(
          i18n.t('inbox.title'),
          style: const TextStyle(
            color: _text,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        actions: [
          IconButton(
            tooltip: i18n.t('inbox.tooltip.newMessage'),
            icon: const Icon(Icons.mark_chat_unread_outlined, color: _text),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const UserSearchScreen()),
              );
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _cardStroke),
              ),
              child: TextField(
                controller: _searchController,
                cursorColor: _text,
                style: const TextStyle(color: _text),
                decoration: InputDecoration(
                  hintText: i18n.t('inbox.search.hint'),
                  hintStyle: const TextStyle(color: _muted2),
                  prefixIcon: const Icon(Icons.search, color: _muted),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bg1, _bg2],
          ),
        ),
        child: StreamBuilder<QuerySnapshot>(
          stream: _firestore
              .collection('conversations')
              .where('participants', arrayContains: _currentUserId)
              .orderBy('lastMessageTimestamp', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: _text),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Text(
                  i18n.t(
                    'inbox.error.generic',
                    vars: {'err': '${snapshot.error}'},
                  ),
                  style: const TextStyle(color: _text),
                ),
              );
            }

            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return const _EmptyState();
            }

            final allChats = snapshot.data!.docs;

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              itemCount: allChats.length,
              itemBuilder: (context, index) {
                final chatDoc = allChats[index];
                final chat = chatDoc.data() as Map<String, dynamic>;
                final chatId = chatDoc.id;

                // boş lastMessage olanları gizle (isteğe bağlı)
                final lastMsgStr = (chat['lastMessage'] ?? '').toString();
                if (lastMsgStr.trim().isEmpty) {
                  return const SizedBox.shrink();
                }

                // “benden sil” (gizli) ise gösterme
                final hiddenFor = List<String>.from(chat['hiddenFor'] ?? []);
                if (hiddenFor.contains(_currentUserId)) {
                  return const SizedBox.shrink();
                }

                final lastMessage =
                    chat['lastMessage'] ??
                    I18n.of(context).t('inbox.noMessage');
                final lastMessageSenderId =
                    chat['lastMessageSenderId'] as String?;
                final lastMessageTimestamp =
                    (chat['lastMessageTimestamp'] as Timestamp?)?.toDate();

                final unreadCounts =
                    chat['unreadCounts'] as Map<String, dynamic>?;
                final myUnreadCount =
                    unreadCounts?[_currentUserId] as int? ?? 0;

                final participants = List<String>.from(
                  chat['participants'] ?? [],
                );
                final otherUser = participants.firstWhere(
                  (id) => id != _currentUserId,
                  orElse: () => '',
                );

                // basit kural: son mesajı ben attıysam “herkesten sil” göster
                final canDeleteForEveryone =
                    (lastMessageSenderId == _currentUserId);

                return FutureBuilder<String>(
                  future: _getUserDisplayName(otherUser),
                  builder: (context, userSnapshot) {
                    final displayName =
                        userSnapshot.data ??
                        I18n.of(context).t('inbox.username.loading');

                    // Arama filtresi
                    if (_searchText.isNotEmpty &&
                        !displayName.toLowerCase().contains(
                          _searchText.toLowerCase(),
                        )) {
                      return const SizedBox.shrink();
                    }

                    if (userSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const _LoadingTile();
                    }
                    if (userSnapshot.hasError) {
                      return const _ErrorTile();
                    }

                    return FutureBuilder<Widget>(
                      future: _getUserAvatar(otherUser),
                      builder: (context, avatarSnapshot) {
                        final avatar =
                            avatarSnapshot.data ??
                            const CircleAvatar(
                              radius: 24,
                              backgroundColor: Color(0xFF111827),
                              child: Icon(Icons.person, color: Colors.white70),
                            );

                        // --- Dismissible (sağdan sola kaydır: BENDEN SİL) ---
                        return Dismissible(
                          key: ValueKey(chatId),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            decoration: BoxDecoration(
                              color: _danger.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _cardStroke),
                            ),
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                const Icon(
                                  Icons.delete_sweep_outlined,
                                  color: _danger,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  I18n.of(context).t('inbox.swipe.hide'),
                                  style: const TextStyle(
                                    color: _danger,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          confirmDismiss: (dir) async {
                            final i18n = I18n.of(context);
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) => AlertDialog(
                                backgroundColor: _card,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                title: Text(
                                  i18n.t('inbox.dialog.hide.title'),
                                  style: const TextStyle(color: _text),
                                ),
                                content: Text(
                                  i18n.t('inbox.dialog.hide.content'),
                                  style: const TextStyle(color: _muted),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: Text(
                                      i18n.t('common.cancel'),
                                      style: const TextStyle(color: _muted),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: Text(
                                      i18n.t('inbox.action.hide'),
                                      style: const TextStyle(
                                        color: _accent,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await _hideConversation(chatId);
                              if (!mounted) return true;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    i18n.t('inbox.snack.hiddenSelf'),
                                  ),
                                  action: SnackBarAction(
                                    label: i18n.t('common.undo'),
                                    onPressed: () =>
                                        _unhideConversation(chatId),
                                  ),
                                ),
                              );
                              return true;
                            }
                            return false;
                          },
                          child: _ChatCard(
                            avatar: avatar,
                            displayName: displayName,
                            timeLabel: _formatTime(lastMessageTimestamp),
                            lastMessage: lastMessageSenderId == _currentUserId
                                ? '${i18n.t("inbox.preview.you")}: $lastMessage'
                                : lastMessage,
                            unreadCount: myUnreadCount,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    chatId: chatId,
                                    otherUserId: otherUser,
                                  ),
                                ),
                              );
                              _markMessagesAsRead(chatId);
                            },
                            onLongPress: () => _showChatActions(
                              chatId: chatId,
                              canDeleteForEveryone: canDeleteForEveryone,
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// -------- UI building blocks ----------

class _ChatCard extends StatelessWidget {
  final Widget avatar;
  final String displayName;
  final String timeLabel;
  final String lastMessage;
  final int unreadCount;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ChatCard({
    required this.avatar,
    required this.displayName,
    required this.timeLabel,
    required this.lastMessage,
    required this.unreadCount,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    const card = _InboxScreenState._card;
    const stroke = _InboxScreenState._cardStroke;
    const text = _InboxScreenState._text;
    const muted = _InboxScreenState._muted;
    const muted2 = _InboxScreenState._muted2;
    const accent = _InboxScreenState._accent;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: card.withOpacity(0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: stroke),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              avatar,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // üst satır: ad + saat
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: text,
                              fontWeight: unreadCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              fontSize: 15.5,
                            ),
                          ),
                        ),
                        if (timeLabel.isNotEmpty)
                          Text(
                            timeLabel,
                            style: TextStyle(
                              color: unreadCount > 0 ? accent : muted,
                              fontWeight: unreadCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // alt satır: son mesaj + okunmamış rozet
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unreadCount > 0 ? text : muted2,
                              fontWeight: unreadCount > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              fontSize: 13.5,
                              height: 1.2,
                            ),
                          ),
                        ),
                        if (unreadCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withOpacity(0.35),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: Text(
                              unreadCount.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ],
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
}

class _LoadingTile extends StatelessWidget {
  const _LoadingTile();

  @override
  Widget build(BuildContext context) {
    const card = _InboxScreenState._card;
    const stroke = _InboxScreenState._cardStroke;
    final i18n = I18n.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card.withOpacity(0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: stroke),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 24,
            backgroundColor: Color(0xFF111827),
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 16),
          Text(
            i18n.t('inbox.loading'),
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _ErrorTile extends StatelessWidget {
  const _ErrorTile();

  @override
  Widget build(BuildContext context) {
    const card = _InboxScreenState._card;
    const stroke = _InboxScreenState._cardStroke;
    final i18n = I18n.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card.withOpacity(0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: stroke),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 24,
            backgroundColor: Color(0xFF111827),
            child: Icon(Icons.error_outline, color: Colors.white),
          ),
          const SizedBox(width: 16),
          Text(
            i18n.t('inbox.error.usernameLoad'),
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 88,
              width: 88,
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _InboxScreenState._cardStroke),
              ),
              child: const Icon(
                Icons.inbox_outlined,
                size: 40,
                color: Colors.white60,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              i18n.t('inbox.empty.title'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              i18n.t('inbox.empty.subtitle'),
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
