// lib/screens/admin_user_list_screen.dart
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fisilti/screens/AllStoriesAdminScreen.dart';
import 'package:fisilti/screens/admin_chat_list_screen.dart';
import 'package:flutter/material.dart';

import 'AdminFlaggedStoriesScreen.dart';
import 'login_screen.dart';

class AdminUserListScreen extends StatefulWidget {
  const AdminUserListScreen({super.key});

  @override
  State<AdminUserListScreen> createState() => _AdminUserListScreenState();
}

class _AdminUserListScreenState extends State<AdminUserListScreen> {
  String searchQuery = "";

  void _logout() async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  void _goToFlaggedStories() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminFlaggedStoriesScreen()),
    );
  }

  void _goToAdminChats() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminChatListScreen()),
    );
  }

  void _deleteUser(String uid) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Kullanıcıyı Sil"),
        content: const Text(
          "Bu kullanıcıyı kalıcı olarak silmek istiyor musunuz?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("İptal"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Sil"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await FirebaseFirestore.instance.collection('users').doc(uid).delete();

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("Kullanıcı silindi.")));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Kullanıcı Listesi (Admin Panel)"),
        actions: [
          IconButton(
            icon: const Icon(Icons.forum_outlined),
            tooltip: "ChatGPT Sohbet Kayıtları",
            onPressed: _goToAdminChats,
          ),
          IconButton(
            icon: const Icon(Icons.warning_amber),
            tooltip: "Uygunsuz Hikayeler",
            onPressed: _goToFlaggedStories,
          ),
          IconButton(
            icon: const Icon(Icons.article),
            tooltip: "Tüm Hikayeler",
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AllStoriesAdminScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: "Çıkış Yap",
            onPressed: _logout,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: "Kullanıcı ara...",
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (val) {
                setState(() => searchQuery = val.trim().toLowerCase());
              },
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text("Bir hata oluştu"));
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final users = snapshot.data!.docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final displayName = (data['displayName'] ?? '')
                      .toString()
                      .toLowerCase();
                  final email = (data['email'] ?? '').toString().toLowerCase();
                  final fullName =
                      "${data['firstName'] ?? ''} ${data['lastName'] ?? ''}"
                          .toLowerCase();
                  return displayName.contains(searchQuery) ||
                      email.contains(searchQuery) ||
                      fullName.contains(searchQuery);
                }).toList();

                if (users.isEmpty) {
                  return const Center(
                    child: Text("Kayıtlı kullanıcı bulunamadı"),
                  );
                }

                return ListView.builder(
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final data = users[index].data() as Map<String, dynamic>;
                    final displayName = data['displayName'] ?? '';
                    final firstName = data['firstName'] ?? '';
                    final lastName = data['lastName'] ?? '';
                    final email = data['email'] ?? '';
                    final isAnonymous = data['isAnonymousUser'] ?? false;
                    final uid = data['uid'];

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      elevation: 2,
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            displayName.isNotEmpty ? displayName[0] : "?",
                          ),
                        ),
                        title: Text(displayName),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Ad: $firstName $lastName"),
                            Text("E-posta: $email"),
                            Text(
                              "Anonim mi? ${isAnonymous ? 'Evet' : 'Hayır'}",
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // 👇 Kullanıcının özel mesaj kutusu (inbox) butonu
                            IconButton(
                              tooltip: "Mesaj Kutusu",
                              icon: const Icon(Icons.message_outlined),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => AdminUserInboxScreen(
                                      userId: uid,
                                      displayName: displayName,
                                    ),
                                  ),
                                );
                              },
                            ),
                            // İsteğe bağlı: ChatGPT kayıtlarına hızlı geçiş
                            IconButton(
                              tooltip: "ChatGPT Kayıtları",
                              icon: const Icon(Icons.forum_outlined),
                              onPressed: _goToAdminChats,
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _deleteUser(uid),
                              tooltip: "Kullanıcıyı Sil",
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// ===============================
/// ADMIN – Kullanıcının Inbox’ı
/// ===============================
class AdminUserInboxScreen extends StatelessWidget {
  final String userId;
  final String displayName;
  const AdminUserInboxScreen({
    super.key,
    required this.userId,
    required this.displayName,
  });

  static const _bg = Color(0xFF0A0F17);
  static const _card = Color(0xFF1F2633);
  static const _stroke = Color(0xFF2C3442);
  static const _text = Colors.white;
  static const _muted = Colors.white70;

  String _formatOtherName(Map<String, dynamic> data, String userId) {
    final participants = List<String>.from(data['participants'] ?? []);
    final other = participants.firstWhere((e) => e != userId, orElse: () => '');
    return other;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          "$displayName • Mesajlar",
          style: const TextStyle(color: _text),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('conversations')
            .where('participants', arrayContains: userId)
            .orderBy('lastMessageTimestamp', descending: true)
            .snapshots(),
        builder: (_, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: _text));
          }
          final items = s.data?.docs ?? [];
          if (items.isEmpty) {
            return const Center(
              child: Text('Sohbet yok', style: TextStyle(color: _muted)),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final d = items[i];
              final m = d.data() as Map<String, dynamic>;

              final otherUid = _formatOtherName(m, userId);
              final lastMsg = (m['lastMessage'] ?? '').toString();
              final ts = (m['lastMessageTimestamp'] as Timestamp?)
                  ?.toDate()
                  .toLocal();

              return FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('users')
                    .doc(otherUid)
                    .get(),
                builder: (_, us) {
                  String otherName = 'Bilinmeyen';
                  ImageProvider? avatar;
                  if (us.hasData && us.data!.exists) {
                    final um = us.data!.data() as Map<String, dynamic>;
                    otherName = (um['displayName'] ?? 'Bilinmeyen').toString();
                    final b64 = (um['profileImageBase64'] ?? '').toString();
                    if (b64.isNotEmpty) {
                      avatar = MemoryImage(base64Decode(b64));
                    }
                  }
                  return InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdminUserChatScreen(
                            chatId: d.id,
                            viewerUserId: userId,
                            otherUserId: otherUid,
                            title: otherName,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _stroke),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundImage: avatar,
                            child: avatar == null
                                ? const Icon(Icons.person)
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  otherName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _text,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  lastMsg.isNotEmpty ? lastMsg : "(Mesaj yok)",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: _muted),
                                ),
                              ],
                            ),
                          ),
                          if (ts != null)
                            Text(
                              "${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}",
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 12,
                              ),
                            ),
                          const Icon(Icons.chevron_right, color: _muted),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// ===============================
/// ADMIN – Kullanıcının bir sohbeti
/// ===============================
class AdminUserChatScreen extends StatelessWidget {
  final String chatId;
  final String viewerUserId; // görüntülemek istediğimiz kullanıcının uid'i
  final String otherUserId;
  final String title;
  const AdminUserChatScreen({
    super.key,
    required this.chatId,
    required this.viewerUserId,
    required this.otherUserId,
    required this.title,
  });

  static const _bg = Color(0xFF0A0F17);
  static const _card = Color(0xFF1F2633);
  static const _text = Colors.white;
  static const _muted = Colors.white70;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(title, style: const TextStyle(color: _text)),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('conversations')
            .doc(chatId)
            .collection('messages')
            .orderBy('timestamp')
            .snapshots(),
        builder: (_, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: _text));
          }
          final msgs = s.data?.docs ?? [];
          if (msgs.isEmpty) {
            return const Center(
              child: Text(
                'Bu sohbette mesaj yok',
                style: TextStyle(color: _muted),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: msgs.length,
            itemBuilder: (_, i) {
              final m = msgs[i].data() as Map<String, dynamic>;
              final text = (m['text'] ?? '').toString();
              final senderId = (m['senderId'] ?? '').toString();
              final isViewer = senderId == viewerUserId;

              return Align(
                alignment: isViewer
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isViewer ? const Color(0xFF24C77A) : _card,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: isViewer ? Colors.black : _text,
                      fontSize: 15,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
      // Admin görünümü: sadece okuma. İstersen altta input koyup mesaj da gönderecek şekilde
      // yetkilendirebilirsin.
    );
  }
}
