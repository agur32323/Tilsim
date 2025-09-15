import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// === KULLANICI LİSTESİ (AYNI) — sadece onTap hedefi değişti ===
class AdminChatListScreen extends StatelessWidget {
  const AdminChatListScreen({super.key});

  static const _bg = Color(0xFF0A0F17);
  static const _card = Color(0xFF1F2633);
  static const _stroke = Color(0xFF2C3442);
  static const _text = Colors.white;
  static const _muted = Colors.white70;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('ChatGPT Sohbetleri', style: TextStyle(color: _text)),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('conversations_admin')
            .orderBy('lastAt', descending: true)
            .snapshots(),
        builder: (_, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: _text));
          }
          final items = s.data?.docs ?? [];
          if (items.isEmpty) {
            return const Center(
              child: Text('Henüz kayıt yok', style: TextStyle(color: _muted)),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final d = items[i];
              final m = d.data() as Map<String, dynamic>;
              final userId = m['userId'] as String? ?? d.id;
              final displayName = (m['displayName'] ?? 'Anonim').toString();
              final lastMessage = (m['lastMessage'] ?? '').toString();

              return InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      // 👇 Artık kullanıcı başlık listesine gidiyoruz
                      builder: (_) => AdminUserThreadsScreen(
                        userId: userId,
                        title: displayName,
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
                      FutureBuilder<DocumentSnapshot>(
                        future: FirebaseFirestore.instance
                            .collection('users')
                            .doc(userId)
                            .get(),
                        builder: (_, us) {
                          if (!us.hasData || !us.data!.exists) {
                            return const CircleAvatar(
                              radius: 22,
                              child: Icon(Icons.person),
                            );
                          }
                          final um = us.data!.data() as Map<String, dynamic>;
                          final b64 =
                              (um['profileImageBase64'] ?? '') as String;
                          if (b64.isEmpty) {
                            return const CircleAvatar(
                              radius: 22,
                              child: Icon(Icons.person),
                            );
                          }
                          return CircleAvatar(
                            radius: 22,
                            backgroundImage: MemoryImage(base64Decode(b64)),
                          );
                        },
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _text,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              lastMessage,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _muted),
                            ),
                          ],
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
      ),
    );
  }
}

// === 1) KULLANICIYA AİT SOHBET BAŞLIKLARI ===
class AdminUserThreadsScreen extends StatefulWidget {
  final String userId;
  final String title;
  const AdminUserThreadsScreen({
    super.key,
    required this.userId,
    required this.title,
  });

  @override
  State<AdminUserThreadsScreen> createState() => _AdminUserThreadsScreenState();
}

class _AdminUserThreadsScreenState extends State<AdminUserThreadsScreen> {
  static const _bg = Color(0xFF0A0F17);
  static const _card = Color(0xFF1F2633);
  static const _stroke = Color(0xFF2C3442);
  static const _text = Colors.white;
  static const _muted = Colors.white70;

  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(widget.title, style: const TextStyle(color: _text)),
      ),
      body: Column(
        children: [
          // Arama (başlıkta)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: TextField(
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              style: const TextStyle(color: _text),
              decoration: InputDecoration(
                hintText: 'Başlığa göre ara…',
                hintStyle: const TextStyle(color: _muted),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: _muted,
                  size: 20,
                ),
                filled: true,
                fillColor: const Color(0xFF111827),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _stroke),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _stroke),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white70),
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(widget.userId)
                  .collection('chatgpt_threads')
                  .orderBy('updatedAt', descending: true)
                  .snapshots(),
              builder: (_, s) {
                if (s.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: _text),
                  );
                }
                final docs = (s.data?.docs ?? []).where((d) {
                  if (_q.isEmpty) return true;
                  final m = d.data() as Map<String, dynamic>;
                  final title = (m['title'] ?? '').toString().toLowerCase();
                  return title.contains(_q);
                }).toList();

                if (docs.isEmpty) {
                  return const Center(
                    child: Text(
                      'Sohbet başlığı yok',
                      style: TextStyle(color: _muted),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(12),
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i];
                    final m = d.data() as Map<String, dynamic>;
                    final title = (m['title'] ?? 'Başlıksız').toString();
                    final last = (m['lastMessage'] ?? '').toString();

                    return InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AdminThreadMessagesScreen(
                              userId: widget.userId,
                              threadId: d.id,
                              title: title,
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
                            const Icon(
                              Icons.forum_rounded,
                              color: _muted,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _text,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    last,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: _muted),
                                  ),
                                ],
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
            ),
          ),
        ],
      ),
    );
  }
}

// === 2) SEÇİLEN BAŞLIĞIN MESAJLARI (CANLI) ===
class AdminThreadMessagesScreen extends StatelessWidget {
  final String userId;
  final String threadId;
  final String title;
  const AdminThreadMessagesScreen({
    super.key,
    required this.userId,
    required this.threadId,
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
            .collection('users')
            .doc(userId)
            .collection('chatgpt_threads')
            .doc(threadId)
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
              child: Text('Mesaj yok', style: TextStyle(color: _muted)),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: msgs.length,
            itemBuilder: (_, i) {
              final m = msgs[i].data() as Map<String, dynamic>;
              final role = (m['role'] ?? 'user').toString();
              final text = (m['text'] ?? '').toString();
              final isAssistant = role == 'assistant';
              return Align(
                alignment: isAssistant
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isAssistant ? const Color(0xFF24C77A) : _card,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: isAssistant ? Colors.black : _text,
                      fontSize: 15,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
