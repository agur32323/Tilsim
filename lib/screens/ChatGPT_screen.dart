// lib/screens/ChatGPT_screen.dart

import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatGPTScreen extends StatefulWidget {
  const ChatGPTScreen({super.key});

  @override
  State<ChatGPTScreen> createState() => _ChatGPTScreenState();
}

class _ChatGPTScreenState extends State<ChatGPTScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// Ekranda gösterilen mesajlar
  final List<_Msg> _messages = [
    const _Msg(role: 'assistant', text: 'Merhaba! Nasıl yardımcı olabilirim?'),
  ];

  bool _sending = false;

  // ---- OpenAI ----
  String get _apiKey =>
      dotenv.env['OPENAI_API_KEY']?.trim() ??
      const String.fromEnvironment('OPENAI_API_KEY');
  static const _model = 'gpt-4o-mini';

  static const _systemPrompt =
      'Sen Fısıltı uygulamasının içindeki yardımcı asistansın. '
      'Yanıtların kısa, nazik ve anlaşılır olsun. Gerektiğinde maddeler kullan. '
      'Kod istenirse Dart/Flutter örnekleri ver.';

  // ---- Firestore / Auth ----
  final _fs = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  String? _uid;
  String? _displayName;

  /// Kullanıcı tarafındaki aktif sohbet (thread)
  String? _activeThreadId;
  String _activeTitle = 'Yeni Sohbet';

  @override
  void initState() {
    super.initState();
    final u = _auth.currentUser;
    _uid = u?.uid;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final d = await _fs.collection('users').doc(uid).get();
      _displayName = d.data()?['displayName']?.toString() ?? 'Anonim';
      if (mounted) setState(() {});
    } catch (_) {}
  }

  // ================== SOHBET GEÇMİŞİ (USER TARAFI) ==================

  /// Aktif thread yoksa oluşturur. İlk kullanıcı mesajının başından başlık üretir.
  Future<void> _ensureThread({String? firstUserMessage}) async {
    if (_uid == null) return;
    if (_activeThreadId != null) return;

    final now = FieldValue.serverTimestamp();
    final title = (firstUserMessage == null || firstUserMessage.isEmpty)
        ? 'Yeni Sohbet'
        : firstUserMessage.length <= 40
        ? firstUserMessage
        : '${firstUserMessage.substring(0, 40)}…';

    final ref = await _fs
        .collection('users')
        .doc(_uid)
        .collection('chatgpt_threads')
        .add({
          'title': title,
          'createdAt': now,
          'updatedAt': now,
          'lastMessage': '',
        });

    setState(() {
      _activeThreadId = ref.id;
      _activeTitle = title;
    });
  }

  /// Mesajı kullanıcı thread’ine yazar, özet alanları günceller.
  Future<void> _persistUserMessage(String role, String text) async {
    final uid = _uid;
    final tid = _activeThreadId;
    if (uid == null || tid == null) return;

    final threadRef = _fs
        .collection('users')
        .doc(uid)
        .collection('chatgpt_threads')
        .doc(tid);

    await threadRef.collection('messages').add({
      'role': role,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
    });

    await threadRef.set({
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': text,
    }, SetOptions(merge: true));
  }

  /// Geçmiş listesini (modal) aç
  void _openHistory() {
    final uid = _uid;
    if (uid == null) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141A24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            AppBar(
              elevation: 0,
              backgroundColor: Colors.transparent,
              centerTitle: true,
              title: const Text(
                'Sohbet Geçmişi',
                style: TextStyle(color: Colors.white),
              ),
              actions: [
                IconButton(
                  tooltip: 'Yeni sohbet',
                  onPressed: () async {
                    // Yeni boş thread aç
                    Navigator.pop(context);
                    setState(() {
                      _messages
                        ..clear()
                        ..add(
                          const _Msg(
                            role: 'assistant',
                            text: 'Merhaba! Nasıl yardımcı olabilirim?',
                          ),
                        );
                      _activeThreadId = null;
                      _activeTitle = 'Yeni Sohbet';
                    });
                  },
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _fs
                    .collection('users')
                    .doc(uid)
                    .collection('chatgpt_threads')
                    .orderBy('updatedAt', descending: true)
                    .snapshots(),
                builder: (context, s) {
                  if (s.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  }
                  final docs = s.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return const Center(
                      child: Text(
                        'Henüz sohbet yok.',
                        style: TextStyle(color: Colors.white70),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final d = docs[i];
                      final m = d.data() as Map<String, dynamic>;
                      final title = (m['title'] ?? 'Başlıksız').toString();
                      final last = (m['lastMessage'] ?? '').toString();

                      return Dismissible(
                        key: ValueKey(d.id),
                        background: Container(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.only(left: 16),
                          color: Colors.redAccent.withOpacity(.8),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        direction: DismissDirection.startToEnd,
                        confirmDismiss: (_) async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: const Text('Sohbeti sil?'),
                              content: const Text(
                                'Bu sohbet kalıcı olarak silinecek.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Vazgeç'),
                                ),
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Sil'),
                                ),
                              ],
                            ),
                          );
                          return ok == true;
                        },
                        onDismissed: (_) async {
                          await d.reference.delete();
                        },
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            side: const BorderSide(color: Colors.white12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          tileColor: const Color(0xFF1B2230),
                          title: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70),
                          ),
                          onTap: () async {
                            Navigator.pop(context);
                            await _loadThread(d.id, title);
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Seçilen thread’in mesajlarını yükler ve aktif yapar.
  Future<void> _loadThread(String threadId, String title) async {
    final uid = _uid;
    if (uid == null) return;
    final q = await _fs
        .collection('users')
        .doc(uid)
        .collection('chatgpt_threads')
        .doc(threadId)
        .collection('messages')
        .orderBy('timestamp')
        .get();

    final loaded = <_Msg>[];
    for (final d in q.docs) {
      final m = d.data();
      loaded.add(
        _Msg(
          role: (m['role'] ?? 'assistant').toString(),
          text: (m['text'] ?? '').toString(),
        ),
      );
    }

    setState(() {
      _activeThreadId = threadId;
      _activeTitle = title;
      _messages
        ..clear()
        ..addAll(
          loaded.isEmpty
              ? [const _Msg(role: 'assistant', text: 'Merhaba!')]
              : loaded,
        );
    });

    _jumpToBottom();
  }

  // ================== ADMIN LOG (DEĞİŞMEDİ) ==================

  Future<void> _logAdminMessage({
    required String role, // 'user' | 'assistant'
    required String text,
  }) async {
    final uid = _uid;
    if (uid == null || text.trim().isEmpty) return;

    final threadRef = _fs.collection('conversations_admin').doc(uid);

    await threadRef.set({
      'userId': uid,
      'displayName': _displayName ?? 'Anonim',
      'lastMessage': text,
      'lastRole': role,
      'lastAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await threadRef.collection('messages').add({
      'role': role,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  // ================== GÖNDER ==================

  Future<void> _send() async {
    final userText = _input.text.trim();
    if (userText.isEmpty || _sending) return;

    // Asistan kapalı mı?
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('assistantEnabled') ?? true;
    if (!enabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chat Asistanı ayarlardan kapalı.')),
        );
      }
      return;
    }

    // Thread yoksa oluştur (ilk mesaj başlık olur)
    await _ensureThread(firstUserMessage: userText);

    setState(() {
      _messages.add(_Msg(role: 'user', text: userText));
      _sending = true;
    });
    _input.clear();
    _jumpToBottom();

    // Kaydet (user thread & admin log)
    await _persistUserMessage('user', userText);
    await _logAdminMessage(role: 'user', text: userText);

    try {
      final reply = await _callOpenAI(_messages);
      setState(() {
        _messages.add(_Msg(role: 'assistant', text: reply));
      });
      _jumpToBottom();

      // Kaydet (user thread & admin log)
      await _persistUserMessage('assistant', reply);
      await _logAdminMessage(role: 'assistant', text: reply);
    } catch (e) {
      final err = 'Hata: $e';
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Chat hatası: $e')));
      }
      await _persistUserMessage('assistant', err);
      await _logAdminMessage(role: 'assistant', text: err);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ================== OPENAI ==================

  Future<String> _callOpenAI(List<_Msg> history) async {
    if (_apiKey.isEmpty) {
      throw 'OPENAI_API_KEY bulunamadı (.env dosyasına ekle).';
    }

    final uri = Uri.parse('https://api.openai.com/v1/chat/completions');

    final msgs = <Map<String, String>>[
      {'role': 'system', 'content': _systemPrompt},
      for (final m in history) {'role': m.role, 'content': m.text},
    ];

    final body = jsonEncode({
      'model': _model,
      'messages': msgs,
      'temperature': 0.7,
    });

    final res = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json; charset=utf-8',
      },
      body: body,
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = utf8.decode(res.bodyBytes);
      final data = jsonDecode(decoded) as Map<String, dynamic>;
      final choice = (data['choices'] as List).first;
      final content = choice['message']?['content']?.toString();
      if (content == null || content.isEmpty) {
        throw 'Boş yanıt döndü.';
      }
      return content.trim();
    } else {
      String msg = 'HTTP ${res.statusCode}';
      try {
        final decoded = utf8.decode(res.bodyBytes);
        final data = jsonDecode(decoded);
        msg = data['error']?['message']?.toString() ?? msg;
      } catch (_) {}
      throw msg;
    }
  }

  // ================== UI ==================

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF0F1420);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(_activeTitle),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Geçmiş',
            icon: const Icon(Icons.history_rounded),
            onPressed: _openHistory,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              itemCount: _messages.length + (_sending ? 1 : 0),
              itemBuilder: (context, index) {
                if (_sending && index == _messages.length) {
                  return const _TypingBubble();
                }
                final m = _messages[index];
                return Align(
                  alignment: m.role == 'user'
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: _Bubble(text: m.text, isUser: m.role == 'user'),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(.25),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 6,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Bir şey yaz…',
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: const Color(0xFF0B1220),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white24),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white24),
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(12)),
                          borderSide: BorderSide(
                            color: Color(0xFF8DF0A9),
                            width: 1.6,
                          ),
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(
                      Icons.send_rounded,
                      color: Color(0xFF8DF0A9),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ====== Basit modeller / bileşenler ======

class _Msg {
  final String role; // 'user' | 'assistant'
  final String text;
  const _Msg({required this.role, required this.text});
}

class _Bubble extends StatelessWidget {
  final String text;
  final bool isUser;
  const _Bubble({super.key, required this.text, required this.isUser});

  @override
  Widget build(BuildContext context) {
    final color = isUser ? const Color(0xFF8DF0A9) : const Color(0xFF1F2937);
    final textColor = isUser ? Colors.black : Colors.white;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * .78,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
          bottomLeft: Radius.circular(isUser ? 14 : 4),
          bottomRight: Radius.circular(isUser ? 4 : 14),
        ),
      ),
      child: Text(text, style: TextStyle(color: textColor, height: 1.33)),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(),
          SizedBox(width: 4),
          _Dot(),
          SizedBox(width: 4),
          _Dot(),
        ],
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({super.key});
  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(
        begin: .6,
        end: 1.0,
      ).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut)),
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: Colors.white70,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
