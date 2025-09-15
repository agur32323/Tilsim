// lib/screens/chat_screen.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:fisilti/i18n/i18n.dart';

// 📷 + Storage
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:mime/mime.dart';

class ChatScreen extends StatefulWidget {
  final String otherUserId;
  final String? chatId;

  const ChatScreen({super.key, required this.otherUserId, this.chatId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  // ---- Tema ----
  static const _bgTop = Color(0xFF0D1B2A);
  static const _bgBot = Color(0xFF0A0F17);
  static const _glass = Color(0xFF111620);
  static const _card = Color(0xFF1F2633);
  static const _stroke = Color(0xFF2C3442);
  static const _text = Colors.white;
  static const _muted = Colors.white70;
  static const _accent = Color(0xFF39E58C);

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<bool> _hasContentVN = ValueNotifier(
    false,
  ); // metin veya bekleyen foto var mı?
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? currentUserId;
  String conversationId = ""; // sadece varsa set edilecek
  String _otherUserDisplayName = "Kullanıcı";
  String? _otherUserProfileImageBase64;

  // --- Yazıyor… ---
  StreamSubscription<DocumentSnapshot>? _typingSub;
  final ValueNotifier<bool> _otherIsTypingVN = ValueNotifier(false);
  Timer? _typingStopper;
  bool _iAmTyping = false;
  bool? _lastSentTyping;

  // --- Okundu yönetimi ---
  bool _updatingReads = false;

  // --- Tek buton akışı için durumlar ---
  File? _pendingImage; // seçildi ama henüz gönderilmedi
  bool _sending = false; // gönderim kilidi/spinner

  // --- Tek görüntülük (view-once) ---
  bool _viewOnce = false; // yalnız fotoğraf seçildiğinde gösterilecek

  @override
  void initState() {
    super.initState();
    currentUserId = _auth.currentUser?.uid;
    _controller.addListener(() {
      final has = _controller.text.trim().isNotEmpty || _pendingImage != null;
      if (_hasContentVN.value != has) _hasContentVN.value = has;
    });

    if (currentUserId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final t = I18n.read(context);
        Navigator.of(context).pop();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.t('chat.error.noSession'))));
      });
      return;
    }

    _fetchOtherUserData();

    if ((widget.chatId ?? '').isNotEmpty) {
      conversationId = widget.chatId!;
      _markMessagesAsReadOnEnter();
      _listenTyping();
      _markAllFromOtherAsRead();
    } else {
      _findExistingConversation();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _typingStopper?.cancel();
    _typingSub?.cancel();
    if (conversationId.isNotEmpty) {
      _setTyping(false);
    }
    _otherIsTypingVN.dispose();
    super.dispose();
  }

  Future<File> _prepareImage(File src, {bool mirror = false}) async {
    try {
      final bytes = await src.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return src;

      // EXIF yönünü fırınla
      img.Image baked = img.bakeOrientation(decoded);

      // İstenirse aynalı yap (selfie etkisi)
      if (mirror) {
        baked = img.flipHorizontal(baked);
      }

      final jpgBytes = img.encodeJpg(baked, quality: 90);
      final fixedPath = src.path.replaceFirst(
        RegExp(r'\.(heic|heif|png|webp)$', caseSensitive: false),
        '.jpg',
      );
      final out = File(
        fixedPath.endsWith('.jpg') ? fixedPath : '${src.path}.jpg',
      );
      await out.writeAsBytes(jpgBytes, flush: true);
      return out;
    } catch (_) {
      return src;
    }
  }

  Future<void> _captureImageForPending() async {
    if (_sending) return;
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (x == null) return;

      final fixed = await _prepareImage(File(x.path)); // 👈 düzelt
      setState(() {
        _pendingImage = fixed;
        _viewOnce = false;
      });
      _hasContentVN.value = true;
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kameraya erişilemedi: ${e.message ?? e.code}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Kamera açılamadı: $e')));
    }
  }

  Future<void> _pickImageForPending() async {
    if (_sending) return;
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (x == null) return;

      final fixed = await _prepareImage(File(x.path)); // 👈 düzelt
      setState(() {
        _pendingImage = fixed;
        _viewOnce = false;
      });
      _hasContentVN.value = true;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Galeri açılamadı: $e')));
    }
  }

  Future<void> _fetchOtherUserData() async {
    try {
      final doc = await _firestore
          .collection('users')
          .doc(widget.otherUserId)
          .get();
      if (!mounted) return;
      if (doc.exists) {
        final m = doc.data();
        setState(() {
          _otherUserDisplayName =
              m?['displayName'] ?? I18n.read(context).t('common.user');
          _otherUserProfileImageBase64 = m?['profileImageBase64'];
        });
      }
    } catch (e) {
      debugPrint("Diğer kullanıcı verisi hatası: $e");
    }
  }

  /// Sadece mevcut konuşmayı bulur; yoksa oluşturmaz.
  Future<void> _findExistingConversation() async {
    if (currentUserId == null) return;

    final qs = await _firestore
        .collection('conversations')
        .where('participants', arrayContains: currentUserId)
        .get();

    for (var d in qs.docs) {
      final parts = List<String>.from(d['participants'] ?? []);
      if (parts.contains(widget.otherUserId)) {
        if (!mounted) return;
        setState(() => conversationId = d.id);
        _markMessagesAsReadOnEnter();
        _listenTyping();
        await _markAllFromOtherAsRead();
        return;
      }
    }

    if (!mounted) return;
    setState(() {});
  }

  Future<void> _markMessagesAsReadOnEnter() async {
    if (currentUserId == null || conversationId.isEmpty) return;
    await _firestore
        .collection('conversations')
        .doc(conversationId)
        .set({
          'unreadCounts': {currentUserId!: 0},
        }, SetOptions(merge: true))
        .catchError((e) => debugPrint("Okundu işaretleme hatası: $e"));
  }

  // ------ Yazıyor… ------
  void _listenTyping() {
    _typingSub?.cancel();
    if (conversationId.isEmpty) return;

    _typingSub = _firestore
        .collection('conversations')
        .doc(conversationId)
        .snapshots()
        .listen((doc) {
          if (!doc.exists) return;
          final data = doc.data();
          if (data == null) return;

          final typing = Map<String, dynamic>.from(data['typing'] ?? {});
          final newVal = (typing[widget.otherUserId] == true);

          if (_otherIsTypingVN.value != newVal) {
            _otherIsTypingVN.value = newVal;
          }
        });
  }

  Future<void> _setTyping(bool v) async {
    if (currentUserId == null || conversationId.isEmpty) return;
    if (_lastSentTyping == v) return;
    _lastSentTyping = v;
    try {
      await _firestore.collection('conversations').doc(conversationId).set({
        'typing': {currentUserId!: v},
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  void _onTypeChanged(String value) {
    final trimmed = value.trim();

    if (trimmed.isEmpty) {
      _typingStopper?.cancel();
      _iAmTyping = false;
      _setTyping(false);
    } else {
      if (conversationId.isNotEmpty && !_iAmTyping) {
        _iAmTyping = true;
        _setTyping(true);
      }
      _typingStopper?.cancel();
      _typingStopper = Timer(const Duration(milliseconds: 1500), () {
        _iAmTyping = false;
        _setTyping(false);
      });
    }
  }

  // ------ OKUNDU (read receipts) ------
  Future<void> _markAllFromOtherAsRead() async {
    if (conversationId.isEmpty || currentUserId == null) return;
    if (_updatingReads) return;
    _updatingReads = true;

    try {
      final qs = await _firestore
          .collection('conversations')
          .doc(conversationId)
          .collection('messages')
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get();

      final batch = _firestore.batch();
      for (final d in qs.docs) {
        final m = d.data() as Map<String, dynamic>;
        if (m['senderId'] == widget.otherUserId) {
          final readBy = Map<String, dynamic>.from(m['readBy'] ?? {});
          if (readBy[currentUserId] == true) continue;
          batch.update(d.reference, {
            'readBy.$currentUserId': true,
            'readAt.$currentUserId': FieldValue.serverTimestamp(),
          });
        }
      }
      await batch.commit();
    } catch (e) {
      debugPrint('okundu toplu güncelleme hatası: $e');
    } finally {
      _updatingReads = false;
    }
  }

  Future<void> _markUnreadFromOtherInSnapshot(QuerySnapshot snap) async {
    if (conversationId.isEmpty || currentUserId == null) return;
    if (_updatingReads) return;
    _updatingReads = true;
    try {
      final batch = _firestore.batch();
      for (final d in snap.docs) {
        final m = d.data() as Map<String, dynamic>;
        if (m['senderId'] == widget.otherUserId) {
          final readBy = Map<String, dynamic>.from(m['readBy'] ?? {});
          if (readBy[currentUserId] == true) continue;
          batch.update(d.reference, {
            'readBy.$currentUserId': true,
            'readAt.$currentUserId': FieldValue.serverTimestamp(),
          });
        }
      }
      await batch.commit();
    } catch (e) {
      debugPrint('snapshot okundu güncelleme hatası: $e');
    } finally {
      _updatingReads = false;
    }
  }

  /// 🔔 Alıcı için notification dokümanı oluşturur
  Future<void> _createMessageNotification({
    required String targetUserId,
    required String convId,
    required String messageId,
    required String textPreview,
  }) async {
    try {
      if (currentUserId == null || currentUserId == targetUserId) return;

      await _firestore
          .collection('users')
          .doc(targetUserId)
          .collection('notifications')
          .add({
            'type': 'message',
            'actorUid': currentUserId,
            'conversationId': convId,
            'messageId': messageId,
            'textPreview': textPreview,
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
          });
    } catch (e) {
      debugPrint('Bildirim yazma hatası: $e');
    }
  }

  /// Eğer konuşma yoksa oluşturur ve id döner
  Future<String> _ensureConversation() async {
    if (conversationId.isNotEmpty) return conversationId;

    final created = await _firestore.collection('conversations').add({
      'participants': [currentUserId, widget.otherUserId],
      'lastMessage': '',
      'lastMessageTimestamp': FieldValue.serverTimestamp(),
      'lastMessageSenderId': '',
      'unreadCounts': {currentUserId: 0, widget.otherUserId: 0},
      'typing': {},
    });
    conversationId = created.id;
    _listenTyping();
    return conversationId;
  }

  // ---------- TEK BUTON AKIŞI ----------
  // içerik yoksa: galeri aç; içerik varsa: gönder
  Future<void> _onPressMainAction() async {
    if (_sending) return;

    final text = _controller.text.trim();
    final hasText = text.isNotEmpty;
    final hasImage = _pendingImage != null;

    if (!hasText && !hasImage) {
      await _pickImageForPending(); // sadece seçim
      return;
    }
    await _sendCombined(text: text, imageFile: _pendingImage);
  }

  // galeriden seç ve beklemeye al (hemen yollama)

  // tek mesajda (opsiyonel metin + opsiyonel foto) gönder
  Future<void> _sendCombined({required String text, File? imageFile}) async {
    if (_sending || currentUserId == null) return;
    setState(() => _sending = true);

    try {
      final convId = await _ensureConversation();
      final ts = FieldValue.serverTimestamp();

      // 1) mesajı placeholder ile oluştur
      final msgRef = await _firestore
          .collection('conversations')
          .doc(convId)
          .collection('messages')
          .add({
            'senderId': currentUserId,
            'text': text.isNotEmpty ? text : null,
            'imageUrl': null,
            'timestamp': ts,
            'readBy': {currentUserId!: true},
            'readAt': {currentUserId!: FieldValue.serverTimestamp()},
            'viewOnce': _viewOnce && (imageFile != null),
            'consumedBy': <String, bool>{},
          });

      String lastPreview = text.isNotEmpty ? text : '[Fotoğraf]';

      // 2) foto varsa yükle ve mesaja yaz
      // ...
      if (imageFile != null) {
        // Artık _prepareImage JPG üretiyor:
        const mime = 'image/jpeg';
        const ext = 'jpg';

        final ref = FirebaseStorage.instance.ref().child(
          'conversations/$convId/messages/${msgRef.id}.$ext',
        );

        await ref.putFile(imageFile, SettableMetadata(contentType: mime));
        final url = await ref.getDownloadURL();
        await msgRef.update({'imageUrl': url});

        if (text.isEmpty) {
          lastPreview = _viewOnce ? '[Tek görüntülük]' : '[Fotoğraf]';
        }
      }
      // ...

      // 3) konuşma özetini güncelle
      await _firestore.collection('conversations').doc(convId).set({
        'lastMessage': lastPreview,
        'lastMessageTimestamp': ts,
        'lastMessageSenderId': currentUserId,
        'unreadCounts': {
          widget.otherUserId: FieldValue.increment(1),
          currentUserId!: 0,
        },
        'lastMessageId': msgRef.id,
      }, SetOptions(merge: true));

      // 4) bildirim
      await _createMessageNotification(
        targetUserId: widget.otherUserId,
        convId: convId,
        messageId: msgRef.id,
        textPreview: lastPreview,
      );

      // 5) UI sıfırla
      _controller.clear();
      _pendingImage = null;
      _iAmTyping = false;
      _setTyping(false);
      _viewOnce = false; // reset
      FocusScope.of(context).unfocus();

      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
      setState(() {});
    } catch (e) {
      debugPrint('Gönderme hatası: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gönderilemedi: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }
  // ---------- /TEK BUTON AKIŞI ----------

  Future<void> _sendTestPushToMe() async {
    if (currentUserId == null) return;
    final t = I18n.read(context);
    try {
      await _firestore
          .collection('users')
          .doc(currentUserId)
          .collection('notifications')
          .add({
            'type': 'message',
            'actorUid': currentUserId,
            'conversationId': conversationId,
            'messageId': 'debug_${DateTime.now().millisecondsSinceEpoch}',
            'textPreview': 'Test push 🔔',
            'createdAt': FieldValue.serverTimestamp(),
            'isRead': false,
          });

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.t('chat.testPush.ok'))));
    } catch (e) {
      debugPrint('Test push yazma hatası: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.t('chat.testPush.err', vars: {'err': '$e'}))),
      );
    }
  }

  // ------ Mesaj aksiyonları ------
  Future<void> _deleteForMe(String messageId) async {
    if (currentUserId == null) return;
    try {
      await _firestore
          .collection('conversations')
          .doc(conversationId)
          .collection('messages')
          .doc(messageId)
          .set({
            'hiddenFor': FieldValue.arrayUnion([currentUserId]),
          }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Benden sil hatası: $e');
    }
  }

  Future<void> _deleteForEveryone(String messageId, bool isMine) async {
    if (!isMine) return;
    try {
      final msgRef = _firestore
          .collection('conversations')
          .doc(conversationId)
          .collection('messages')
          .doc(messageId);

      await msgRef.set({
        'deletedForAll': true,
        'deletedAt': FieldValue.serverTimestamp(),
        'text': null,
        'imageUrl': null,
      }, SetOptions(merge: true));

      await _firestore.collection('conversations').doc(conversationId).set({
        'lastMessage': I18n.read(context).t('chat.msg.deletedShort'),
        'lastMessageTimestamp': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Herkesten sil hatası: $e');
    }
  }

  Future<void> _copyMessage(String text) async {
    if (text.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(I18n.read(context).t('chat.copy.ok'))),
    );
  }

  Future<void> _editMessage(DocumentSnapshot msgDoc, String currentText) async {
    final t = I18n.read(context);
    final me = (msgDoc['senderId'] == currentUserId);
    final deleted =
        (msgDoc.data() as Map<String, dynamic>)['deletedForAll'] == true;

    final controller = TextEditingController(text: currentText);

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1F2633),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          t.t('chat.actions.edit.title'),
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          maxLines: 5,
          minLines: 1,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: t.t('chat.actions.edit.placeholder'),
            hintStyle: const TextStyle(color: Colors.white54),
            border: const OutlineInputBorder(),
          ),
          readOnly: !(me && !deleted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.t('common.cancel')),
          ),
          TextButton(
            onPressed: !(me && !deleted)
                ? null
                : () async {
                    final newText = controller.text.trim();
                    if (newText.isNotEmpty && newText != currentText) {
                      await msgDoc.reference.update({
                        'text': newText,
                        'edited': true,
                        'editedAt': FieldValue.serverTimestamp(),
                      });
                    }
                    if (Navigator.canPop(context)) Navigator.pop(context);
                  },
            child: Text(t.t('common.save')),
          ),
        ],
      ),
    );
  }

  void _showMessageActions({
    required DocumentSnapshot msgDoc,
    required Map<String, dynamic> m,
    required bool isMe,
    required bool isDeletedForAll,
  }) {
    final t = I18n.read(context);
    final String messageId = msgDoc.id;
    final String currentText = (m['text'] ?? '').toString();
    final bool hasImage = ((m['imageUrl'] ?? '') as String).isNotEmpty;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16202C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) {
        return SafeArea(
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

              if (!isDeletedForAll && !hasImage)
                ListTile(
                  leading: const Icon(Icons.copy, color: Colors.white70),
                  title: Text(
                    t.t('chat.actions.copy'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _copyMessage(currentText);
                  },
                ),

              if (isMe && !isDeletedForAll && !hasImage)
                ListTile(
                  leading: const Icon(Icons.edit, color: Colors.white70),
                  title: Text(
                    t.t('chat.actions.edit'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _editMessage(msgDoc, currentText);
                  },
                ),

              ListTile(
                leading: const Icon(
                  Icons.visibility_off_outlined,
                  color: Colors.white70,
                ),
                title: Text(
                  t.t('chat.actions.deleteForMe'),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  await _deleteForMe(messageId);
                },
              ),

              if (isMe && !isDeletedForAll)
                ListTile(
                  leading: const Icon(
                    Icons.delete_forever_outlined,
                    color: Colors.redAccent,
                  ),
                  title: Text(
                    t.t('chat.actions.deleteForAll'),
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    await _deleteForEveryone(messageId, isMe);
                  },
                ),

              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  t.t('common.cancel'),
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  // --- UI yardımcıları ---
  Widget _buildProfileImage(String uid) {
    return FutureBuilder<DocumentSnapshot>(
      future: _firestore.collection('users').doc(uid).get(),
      builder: (_, s) {
        if (!s.hasData || !s.data!.exists) {
          return const CircleAvatar(
            radius: 18,
            backgroundColor: Color(0xFF161A23),
            child: Icon(Icons.person, color: Colors.white),
          );
        }
        final m = s.data!.data() as Map<String, dynamic>;
        final b64 = m['profileImageBase64'];
        if (b64 != null && (b64 as String).isNotEmpty) {
          return CircleAvatar(
            radius: 18,
            backgroundImage: MemoryImage(base64Decode(b64)),
          );
        }
        return const CircleAvatar(
          radius: 18,
          backgroundColor: Color(0xFF161A23),
          child: Icon(Icons.person, color: Colors.white),
        );
      },
    );
  }

  String _formatMessageTime(Timestamp? ts) {
    if (ts == null) return '';
    final t = I18n.read(context);
    final dt = ts.toDate();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);

    if (msgDay.isAtSameMomentAs(today)) {
      return DateFormat.Hm().format(dt);
    } else if (msgDay.isAtSameMomentAs(
      today.subtract(const Duration(days: 1)),
    )) {
      return '${t.t('time.yesterday')} ${DateFormat.Hm().format(dt)}';
    } else if (now.difference(dt).inDays < 7) {
      return DateFormat.E('tr_TR').add_Hm().format(dt);
    } else {
      return DateFormat('dd/MM/yyyy HH:mm').format(dt);
    }
  }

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
      backgroundColor: const Color(0xFF161A23),
      child: const Icon(Icons.person, color: Colors.white),
    );
  }

  void _openImageFull(String url, String heroTag) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        barrierColor: Colors.black,
        pageBuilder: (_, __, ___) =>
            _FullScreenPhoto(imageUrl: url, heroTag: heroTag),
      ),
    );
  }

  Future<void> _openViewOnce({
    required String messageId,
    required String convId,
    required String imageUrl,
  }) async {
    // Tam ekran göster
    await Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        barrierColor: Colors.black,
        pageBuilder: (_, __, ___) =>
            _FullScreenPhoto(imageUrl: imageUrl, heroTag: 'vo-$messageId'),
      ),
    );

    // Çıkışta tüketildi olarak işaretle
    try {
      final msgRef = _firestore
          .collection('conversations')
          .doc(convId)
          .collection('messages')
          .doc(messageId);

      await msgRef.set({
        'consumedBy': {currentUserId!: true},
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('view-once consume mark error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = I18n.of(context);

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
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: _text),
            onPressed: () => Navigator.pop(context),
          ),
          titleSpacing: 0,
          title: Row(
            children: [
              _otherAvatar(radius: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _otherUserDisplayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: _otherIsTypingVN,
                      builder: (_, isTyping, __) => AnimatedOpacity(
                        opacity: isTyping ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Text(
                          t.t('chat.typing'),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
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
        body: Column(
          children: [
            // MESAJLAR
            Expanded(
              child: conversationId.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.chat_bubble_outline,
                            size: 64,
                            color: _muted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            t.t('chat.empty.start'),
                            style: const TextStyle(color: _muted),
                          ),
                        ],
                      ),
                    )
                  : StreamBuilder<QuerySnapshot>(
                      stream: _firestore
                          .collection('conversations')
                          .doc(conversationId)
                          .collection('messages')
                          .orderBy('timestamp', descending: true)
                          .snapshots(),
                      builder: (_, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(color: _text),
                          );
                        }
                        if (!snap.hasData || snap.data!.docs.isEmpty) {
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.chat_bubble_outline,
                                size: 64,
                                color: _muted,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                t.t('chat.empty.none'),
                                style: const TextStyle(color: _muted),
                              ),
                            ],
                          );
                        }

                        final items = snap.data!.docs;

                        // 👇 yeni gelenleri okunduya çek
                        _markUnreadFromOtherInSnapshot(snap.data!);

                        return ListView.builder(
                          controller: _scrollController,
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final doc = items[i];
                            final m = doc.data() as Map<String, dynamic>;

                            // “Benden sil”
                            final hiddenFor = List<String>.from(
                              m['hiddenFor'] ?? [],
                            );
                            if (currentUserId != null &&
                                hiddenFor.contains(currentUserId)) {
                              return const SizedBox.shrink();
                            }

                            final isMe = m['senderId'] == currentUserId;
                            final ts = m['timestamp'] as Timestamp?;
                            final maxW =
                                MediaQuery.of(context).size.width * 0.78;
                            final isDeletedForAll =
                                (m['deletedForAll'] == true);
                            final isEdited = (m['edited'] == true);

                            final readBy = Map<String, dynamic>.from(
                              m['readBy'] ?? {},
                            );
                            final bool isReadByOther =
                                readBy[widget.otherUserId] == true;

                            final radius = BorderRadius.only(
                              topLeft: const Radius.circular(18),
                              topRight: const Radius.circular(18),
                              bottomLeft: Radius.circular(isMe ? 18 : 6),
                              bottomRight: Radius.circular(isMe ? 6 : 18),
                            );

                            final String imageUrl = (m['imageUrl'] ?? '')
                                .toString();
                            final bool hasImage = imageUrl.isNotEmpty;

                            final tt = I18n.read(context);
                            String displayText = isDeletedForAll
                                ? tt.t('chat.msg.deleted')
                                : (m['text'] ?? '').toString();
                            if (!isDeletedForAll &&
                                isEdited &&
                                displayText.isNotEmpty) {
                              displayText =
                                  '${displayText}  (${tt.t('chat.msg.edited')})';
                            }

                            Widget bubbleContent;

                            if (!isDeletedForAll && hasImage) {
                              final bool isViewOnce = m['viewOnce'] == true;
                              final Map<String, dynamic> consumedBy =
                                  Map<String, dynamic>.from(
                                    m['consumedBy'] ?? {},
                                  );
                              final bool openedByMe =
                                  consumedBy[currentUserId] == true;
                              final bool openedByOther =
                                  consumedBy[widget.otherUserId] == true;

                              if (isViewOnce) {
                                // Gönderen asla açamaz; alıcı 1 kez açar.
                                final bool lockedForMe = isMe
                                    ? true
                                    : openedByMe;
                                final String label = isMe
                                    ? (openedByOther
                                          ? 'Tek görüntülük • açıldı'
                                          : 'Tek görüntülük fotoğraf (bekliyor)')
                                    : (openedByMe
                                          ? 'Tek görüntülük • açıldı'
                                          : 'Tek görüntülük fotoğraf');

                                bubbleContent = Column(
                                  crossAxisAlignment: isMe
                                      ? CrossAxisAlignment.end
                                      : CrossAxisAlignment.start,
                                  children: [
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: (!isMe && !lockedForMe)
                                          ? () => _openViewOnce(
                                              messageId: doc.id,
                                              convId: conversationId,
                                              imageUrl: imageUrl,
                                            )
                                          : null,
                                      child: Container(
                                        width: maxW,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 18,
                                          horizontal: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F1520),
                                          borderRadius: radius,
                                          border: Border.all(color: _stroke),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              lockedForMe
                                                  ? Icons.lock_outline
                                                  : Icons.looks_one,
                                              color: Colors.white70,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                label,
                                                style: const TextStyle(
                                                  color: _text,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _formatMessageTime(ts),
                                          style: TextStyle(
                                            color: isMe
                                                ? Colors.white70
                                                : _muted,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                        if (isMe) ...[
                                          const SizedBox(width: 6),
                                          Icon(
                                            isReadByOther
                                                ? Icons.done_all
                                                : Icons.check,
                                            size: 16,
                                            color: Colors.white70,
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (displayText.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: maxW,
                                        ),
                                        child: Text(
                                          displayText,
                                          style: const TextStyle(
                                            color: _text,
                                            fontSize: 15.5,
                                            height: 1.3,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              } else {
                                // --- Normal görsel ---
                                final heroTag = 'msg-img-${doc.id}';
                                bubbleContent = Column(
                                  crossAxisAlignment: isMe
                                      ? CrossAxisAlignment.end
                                      : CrossAxisAlignment.start,
                                  children: [
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () =>
                                          _openImageFull(imageUrl, heroTag),
                                      child: Hero(
                                        tag: heroTag,
                                        child: ClipRRect(
                                          borderRadius: radius,
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: maxW,
                                              maxHeight:
                                                  MediaQuery.of(
                                                    context,
                                                  ).size.height *
                                                  0.5,
                                            ),
                                            child: AspectRatio(
                                              aspectRatio: 4 / 3,
                                              child: Image.network(
                                                imageUrl,
                                                fit: BoxFit.cover,
                                                loadingBuilder: (c, w, p) {
                                                  if (p == null) return w;
                                                  return Container(
                                                    color: Colors.black12,
                                                    child: const Center(
                                                      child:
                                                          CircularProgressIndicator(),
                                                    ),
                                                  );
                                                },
                                                errorBuilder: (_, __, ___) =>
                                                    Container(
                                                      color: Colors.black12,
                                                      alignment:
                                                          Alignment.center,
                                                      child: const Icon(
                                                        Icons.broken_image,
                                                        color: Colors.white54,
                                                      ),
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _formatMessageTime(ts),
                                          style: TextStyle(
                                            color: isMe
                                                ? Colors.white70
                                                : _muted,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                        if (isMe) ...[
                                          const SizedBox(width: 6),
                                          Icon(
                                            isReadByOther
                                                ? Icons.done_all
                                                : Icons.check,
                                            size: 16,
                                            color: Colors.white70,
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (displayText.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: maxW,
                                        ),
                                        child: Text(
                                          displayText,
                                          style: const TextStyle(
                                            color: _text,
                                            fontSize: 15.5,
                                            height: 1.3,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              }
                            } else {
                              // metin balonu
                              bubbleContent = Column(
                                crossAxisAlignment: isMe
                                    ? CrossAxisAlignment.end
                                    : CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayText,
                                    style: TextStyle(
                                      color: isMe
                                          ? (isDeletedForAll
                                                ? Colors.black54
                                                : Colors.black)
                                          : (isDeletedForAll
                                                ? Colors.white54
                                                : _text),
                                      fontSize: 15.5,
                                      height: 1.3,
                                      fontWeight: isDeletedForAll
                                          ? FontWeight.w400
                                          : FontWeight.w500,
                                      fontStyle: isDeletedForAll
                                          ? FontStyle.italic
                                          : FontStyle.normal,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _formatMessageTime(ts),
                                        style: TextStyle(
                                          color: isMe
                                              ? Colors.black.withOpacity(0.6)
                                              : _muted,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                      if (isMe) ...[
                                        const SizedBox(width: 6),
                                        Icon(
                                          isReadByOther
                                              ? Icons.done_all
                                              : Icons.check,
                                          size: 16,
                                          color: isReadByOther
                                              ? (isDeletedForAll
                                                    ? Colors.black45
                                                    : Colors.black87)
                                              : (isDeletedForAll
                                                    ? Colors.black26
                                                    : Colors.black54),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              );
                            }

                            final bubble = ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width * 0.78,
                              ),
                              child: Container(
                                padding:
                                    (m['imageUrl'] ?? '').toString().isNotEmpty
                                    ? const EdgeInsets.all(0)
                                    : const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                decoration: BoxDecoration(
                                  borderRadius: radius,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.20),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                  border: Border.all(
                                    color: isMe
                                        ? _accent.withOpacity(0.15)
                                        : _stroke,
                                    width: 1,
                                  ),
                                  color:
                                      (m['imageUrl'] ?? '')
                                          .toString()
                                          .isNotEmpty
                                      ? Colors.transparent
                                      : (isMe ? null : _card),
                                  gradient:
                                      ((m['imageUrl'] ?? '')
                                              .toString()
                                              .isEmpty &&
                                          isMe)
                                      ? const LinearGradient(
                                          colors: [_accent, Color(0xFF24C77A)],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        )
                                      : null,
                                ),
                                child: bubbleContent,
                              ),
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
                                    _buildProfileImage(m['senderId']),
                                    const SizedBox(width: 8),
                                  ],
                                  GestureDetector(
                                    onLongPress: () => _showMessageActions(
                                      msgDoc: doc,
                                      m: m,
                                      isMe: isMe,
                                      isDeletedForAll:
                                          (m['deletedForAll'] == true),
                                    ),
                                    child: bubble,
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

            // GİRİŞ ALANI (tek buton + pending preview + 1x toggle yalnız foto varsa)
            SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  color: _glass.withOpacity(0.65),
                  border: Border(top: BorderSide(color: _stroke, width: 1)),
                ),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_pendingImage != null) ...[
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              _pendingImage!,
                              width: 88,
                              height: 88,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Kaldır',
                            onPressed: _sending
                                ? null
                                : () => setState(() => _pendingImage = null),
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: _card,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: _stroke),
                            ),
                            child: TextField(
                              controller: _controller,
                              minLines: 1,
                              maxLines: 5,
                              textInputAction: TextInputAction.newline,
                              decoration: InputDecoration(
                                hintText: _pendingImage == null
                                    ? t.t('chat.input.hint')
                                    : 'Altyazı ekleyin (isteğe bağlı)…',
                                hintStyle: const TextStyle(color: _muted),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                              ),
                              style: const TextStyle(
                                color: _text,
                                fontSize: 15,
                              ),
                              cursorColor: _text,
                              onChanged: _onTypeChanged,
                            ),
                          ),
                        ),

                        // --- Tek görüntülük toggle (sadece foto seçiliyken) ---
                        if (_pendingImage != null) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => setState(() => _viewOnce = !_viewOnce),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _viewOnce
                                    ? const Color(0xFF24C77A)
                                    : Colors.white10,
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Icon(
                                Icons.looks_one,
                                size: 18,
                                color: _viewOnce
                                    ? Colors.black
                                    : Colors.white70,
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(width: 8),

                        // --- 📷 Kamera ile çek ---
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _sending ? null : _captureImageForPending,
                            borderRadius: BorderRadius.circular(24),
                            child: const Padding(
                              padding: EdgeInsets.all(10),
                              child: Icon(
                                Icons.camera_alt,
                                color: _text,
                                size: 22,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        // --- Yeşil ana buton: gönder / galeri ---
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _sending ? null : _onPressMainAction,
                            borderRadius: BorderRadius.circular(24),
                            child: Ink(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [_accent, Color(0xFF24C77A)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: _sending
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.black,
                                        ),
                                      )
                                    : Icon(
                                        (_controller.text.trim().isNotEmpty ||
                                                _pendingImage != null)
                                            ? Icons.send_rounded
                                            : Icons
                                                  .photo, // içerik yoksa galeri açar
                                        color: Colors.black,
                                        size: 22,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenPhoto extends StatelessWidget {
  final String imageUrl;
  final String heroTag;
  const _FullScreenPhoto({required this.imageUrl, required this.heroTag});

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
                    child: Image.network(imageUrl, fit: BoxFit.contain),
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
