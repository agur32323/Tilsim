import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:fisilti/i18n/i18n.dart'; // ✅ i18n

class ChatScreen extends StatefulWidget {
  final String otherUserId; // Mesajlaşılacak kullanıcı ID
  final String? chatId; // Var olan konuşma ID'si (opsiyonel)

  const ChatScreen({super.key, required this.otherUserId, this.chatId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? currentUserId;
  String conversationId = "";
  String _otherUserDisplayName = "Kullanıcı"; // i18n ile init’te güncellenecek
  String? _otherUserProfileImageBase64;

  @override
  void initState() {
    super.initState();
    currentUserId = _auth.currentUser?.uid;

    if (currentUserId == null) {
      // Ekran renderlandıktan sonra Snackbar göstermek için
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).pop();
          final i18n = I18n.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(i18n.t('chat.error.noSession'))),
          );
        }
      });
      return;
    }

    if (widget.chatId != null && widget.chatId!.isNotEmpty) {
      conversationId = widget.chatId!;
      _fetchOtherUserData();
      _markMessagesAsReadOnEnter();
    } else {
      _initializeConversation();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initializeConversation() async {
    if (currentUserId == null) return;

    // Var olan konuşmayı ara
    final conversationQuery = await _firestore
        .collection('conversations')
        .where('participants', arrayContains: currentUserId)
        .get();

    for (var doc in conversationQuery.docs) {
      final participants = List<String>.from(doc['participants'] ?? []);
      if (participants.contains(widget.otherUserId)) {
        if (!mounted) return;
        setState(() => conversationId = doc.id);
        _fetchOtherUserData();
        _markMessagesAsReadOnEnter();
        return;
      }
    }

    // Yeni konuşma oluştur
    final newConversation = await _firestore.collection('conversations').add({
      'participants': [currentUserId, widget.otherUserId],
      'lastMessage': '',
      'lastMessageTimestamp': FieldValue.serverTimestamp(),
      'lastMessageSenderId': '',
      'unreadCounts': {currentUserId: 0, widget.otherUserId: 0},
    });

    if (!mounted) return;
    setState(() => conversationId = newConversation.id);
    _fetchOtherUserData();
    _markMessagesAsReadOnEnter();
  }

  // Diğer kullanıcının displayName ve profil resmini çek
  Future<void> _fetchOtherUserData() async {
    try {
      final userDoc = await _firestore
          .collection('users')
          .doc(widget.otherUserId)
          .get();
      if (!mounted) return;
      final i18n = I18n.of(context);
      if (userDoc.exists) {
        final data = userDoc.data();
        setState(() {
          _otherUserDisplayName =
              data?['displayName'] ?? i18n.t('chat.user.fallbackName');
          _otherUserProfileImageBase64 = data?['profileImageBase64'];
        });
      } else {
        setState(() {
          _otherUserDisplayName = i18n.t('chat.user.fallbackName');
        });
      }
    } catch (e) {
      debugPrint("Diğer kullanıcı verilerini çekerken hata: $e");
      if (mounted) {
        setState(() {
          _otherUserDisplayName = I18n.of(context).t('chat.user.fallbackName');
        });
      }
    }
  }

  // Mesajları okundu olarak işaretle
  Future<void> _markMessagesAsReadOnEnter() async {
    if (currentUserId == null || conversationId.isEmpty) return;

    await _firestore
        .collection('conversations')
        .doc(conversationId)
        .update({'unreadCounts.$currentUserId': 0})
        .catchError((error) {
          debugPrint("Mesajları okundu olarak işaretlerken hata: $error");
        });
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || conversationId.isEmpty || currentUserId == null) return;

    final messageTimestamp = FieldValue.serverTimestamp();

    // 1) Mesajı ekle
    await _firestore
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .add({
          'senderId': currentUserId,
          'text': text,
          'timestamp': messageTimestamp,
        });

    // 2) Konuşma özetini güncelle
    final conversationRef = _firestore
        .collection('conversations')
        .doc(conversationId);
    await conversationRef
        .update({
          'lastMessage': text,
          'lastMessageTimestamp': messageTimestamp,
          'lastMessageSenderId': currentUserId,
          'unreadCounts.${widget.otherUserId}': FieldValue.increment(1),
          'unreadCounts.$currentUserId': 0,
        })
        .catchError((error) {
          debugPrint("Konuşma belgesini güncellerken hata: $error");
        });

    _controller.clear();

    // En alta kaydır
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0, // reverse:true olduğundan 0.0 en alt
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  /// Profil resmi gösterimi
  Widget _buildProfileImage(String senderId) {
    if (senderId == currentUserId) {
      // Kendi avatarım
      return FutureBuilder<DocumentSnapshot>(
        future: _firestore.collection('users').doc(currentUserId).get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const CircleAvatar(
              radius: 18,
              backgroundColor: Color(0xFF1A1A1A),
              child: Icon(Icons.person, color: Colors.white),
            );
          }
          final data = snapshot.data!.data() as Map<String, dynamic>;
          final base64Image = data['profileImageBase64'];
          if (base64Image != null && base64Image.isNotEmpty) {
            return CircleAvatar(
              radius: 18,
              backgroundImage: MemoryImage(base64Decode(base64Image)),
            );
          }
          return const CircleAvatar(
            radius: 18,
            backgroundColor: Color(0xFF1A1A1A),
            child: Icon(Icons.person, color: Colors.white),
          );
        },
      );
    } else {
      // Karşı tarafın avatarı
      if (_otherUserProfileImageBase64 != null &&
          _otherUserProfileImageBase64!.isNotEmpty) {
        return CircleAvatar(
          radius: 18,
          backgroundImage: MemoryImage(
            base64Decode(_otherUserProfileImageBase64!),
          ),
        );
      } else {
        return const CircleAvatar(
          radius: 18,
          backgroundColor: Color(0xFF1A1A1A),
          child: Icon(Icons.person, color: Colors.white),
        );
      }
    }
  }

  // Mesaj zamanını biçimlendir
  String _formatMessageTime(BuildContext context, Timestamp? timestamp) {
    if (timestamp == null) return '';
    final i18n = I18n.of(context);
    final dateTime = timestamp.toDate();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);

    // Cihaz dilini kullan (örn. tr_TR / en_US)
    final localeStr = Localizations.localeOf(context).toString();

    if (messageDate.isAtSameMomentAs(today)) {
      return DateFormat.Hm(localeStr).format(dateTime); // 14:05
    } else if (messageDate.isAtSameMomentAs(
      today.subtract(const Duration(days: 1)),
    )) {
      final hm = DateFormat.Hm(localeStr).format(dateTime);
      return i18n.t('chat.date.yesterday', vars: {'time': hm}); // Dün 14:05
    } else if (now.difference(dateTime).inDays < 7) {
      // Örn: Tue 14:05 (yerel kısaltma)
      return DateFormat.E(localeStr).add_Hm().format(dateTime);
    } else {
      return DateFormat('dd/MM/yyyy HH:mm', localeStr).format(dateTime);
    }
  }

  // AppBar avatarı (beklemeden)
  Widget _otherAvatar({double radius = 18}) {
    if (_otherUserProfileImageBase64 != null &&
        _otherUserProfileImageBase64!.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: MemoryImage(
          base64Decode(_otherUserProfileImageBase64!),
        ),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF1A1A1A),
      child: const Icon(Icons.person, color: Colors.white),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF1A1A1A);
    const card = Color(0xFF2C2C2C);
    const myBubble = Color(0xFF667eea);
    final i18n = I18n.of(context);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        titleSpacing: 0,
        title: Row(
          children: [
            _otherAvatar(radius: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _otherUserDisplayName.isEmpty
                    ? i18n.t('chat.user.fallbackName')
                    : _otherUserDisplayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // MESAJLAR
          Expanded(
            child: conversationId.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : StreamBuilder<QuerySnapshot>(
                    stream: _firestore
                        .collection('conversations')
                        .doc(conversationId)
                        .collection('messages')
                        .orderBy('timestamp', descending: true)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        );
                      }

                      if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline,
                                size: 64,
                                color: Colors.white.withOpacity(0.5),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                i18n.t('chat.empty.noMessages'),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      final messages = snapshot.data!.docs;

                      return ListView.builder(
                        controller: _scrollController,
                        reverse: true, // en yeni en altta görünsün
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final data =
                              messages[index].data() as Map<String, dynamic>;
                          final isMe = data['senderId'] == currentUserId;
                          final timestamp = data['timestamp'] as Timestamp?;

                          // Maksimum baloncuk genişliği
                          final maxW = MediaQuery.of(context).size.width * 0.72;

                          final radius = BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(isMe ? 18 : 6),
                            bottomRight: Radius.circular(isMe ? 6 : 18),
                          );

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: isMe
                                  ? MainAxisAlignment.end
                                  : MainAxisAlignment.start,
                              children: [
                                if (!isMe) ...[
                                  _buildProfileImage(data['senderId']),
                                  const SizedBox(width: 8),
                                ],
                                ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: maxW),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isMe ? myBubble : card,
                                      borderRadius: radius,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.18),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.06),
                                        width: 0.6,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: isMe
                                          ? CrossAxisAlignment.end
                                          : CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (data['text'] ?? '').toString(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15.5,
                                            height: 1.3,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          _formatMessageTime(
                                            context,
                                            timestamp,
                                          ),
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (isMe) ...[
                                  const SizedBox(width: 8),
                                  _buildProfileImage(currentUserId!),
                                ],
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),

          // GİRİŞ ALANI
          SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: const BoxDecoration(
                color: bg,
                border: Border(
                  top: BorderSide(color: Color(0xFF2C2C2C), width: 0.6),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Colors.white24, width: 0.8),
                      ),
                      child: TextField(
                        controller: _controller,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        decoration: InputDecoration(
                          hintText: i18n.t('chat.input.hint'),
                          hintStyle: const TextStyle(color: Colors.white54),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                        cursorColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Material(
                    color: const Color(0xFF667eea),
                    elevation: 4,
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      onTap: _sendMessage,
                      borderRadius: BorderRadius.circular(24),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Icon(Icons.send, color: Colors.white, size: 22),
                      ),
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
