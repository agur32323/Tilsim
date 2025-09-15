import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'chat_screen.dart';

class UserSearchScreen extends StatefulWidget {
  const UserSearchScreen({super.key});

  @override
  State<UserSearchScreen> createState() => _UserSearchScreenState();
}

class _UserSearchScreenState extends State<UserSearchScreen> {
  // — HomeScreen ile aynı palet —
  static const Color _bgTop = Color(0xFF0D1B2A);
  static const Color _bgBottom = Color(0xFF0A0F17);
  static const Color _card = Color(0xFF1F2633);
  static const Color _cardStroke = Color(0xFF2C3442);
  static const Color _glass = Color(0xFF111620);
  static const Color _text = Colors.white;
  static const Color _muted = Colors.white70;
  static const Color _accent = Color(0xFF39E58C);

  final TextEditingController _searchController = TextEditingController();
  String currentUserId = FirebaseAuth.instance.currentUser?.uid ?? "";
  List<Map<String, dynamic>> searchResults = [];
  bool isLoading = false;

  Future<void> _searchUsers(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      setState(() => searchResults = []);
      return;
    }

    setState(() => isLoading = true);

    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .where('displayName', isGreaterThanOrEqualTo: q)
        .where('displayName', isLessThanOrEqualTo: '$q\uf8ff')
        .get();

    setState(() {
      searchResults = snapshot.docs
          .where((doc) => doc.id != currentUserId)
          .map(
            (doc) => {
              'uid': doc.id,
              'displayName': doc['displayName'] ?? 'Anonim',
              'profileImageBase64': doc['profileImageBase64'],
            },
          )
          .toList();
      isLoading = false;
    });
  }

  void _openChat(String otherUserId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(otherUserId: otherUserId),
      ),
    );
  }

  Widget _buildProfileImage(String? base64Image) {
    if (base64Image != null && base64Image.isNotEmpty) {
      return CircleAvatar(
        radius: 24,
        backgroundImage: MemoryImage(base64Decode(base64Image)),
      );
    }
    return const CircleAvatar(
      radius: 24,
      backgroundColor: Color(0xFF161A23),
      child: Icon(Icons.person, color: Colors.white),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      // Arka plan gradient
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
          title: const Text(
            "Kullanıcı Ara",
            style: TextStyle(
              color: _text,
              fontWeight: FontWeight.w800,
              fontSize: 20,
              letterSpacing: 0.2,
            ),
          ),
          centerTitle: true,
        ),
        body: Column(
          children: [
            // — Arama Kutusu (glass)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Container(
                decoration: BoxDecoration(
                  color: _glass.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: _cardStroke),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(color: _text),
                  cursorColor: _text,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.search,
                      color: _muted,
                      size: 22,
                    ),
                    suffixIcon: (_searchController.text.isNotEmpty)
                        ? IconButton(
                            icon: const Icon(Icons.clear, color: _muted),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => searchResults = []);
                            },
                          )
                        : null,
                    hintText: "Kullanıcı ara...",
                    hintStyle: const TextStyle(color: _muted),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                  onChanged: (_) => setState(() {}), // suffix görünürlüğü
                  onSubmitted: _searchUsers,
                ),
              ),
            ),

            if (isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 8, bottom: 8),
                child: CircularProgressIndicator(color: _text),
              ),

            // — Sonuç Listesi
            Expanded(
              child: searchResults.isEmpty
                  ? _EmptyState(
                      showTopSpace: !isLoading,
                      text: _searchController.text.isEmpty
                          ? "Aramak için yukarıdaki kutuyu kullanın."
                          : "Sonuç bulunamadı.",
                    )
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      itemCount: searchResults.length,
                      itemBuilder: (context, index) {
                        final user = searchResults[index];
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openChat(user['uid']),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _card,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _cardStroke),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.30),
                                  blurRadius: 14,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                _buildProfileImage(user['profileImageBase64']),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    user['displayName'],
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _text,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: "Mesaj gönder",
                                  child: Ink(
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.05),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: IconButton(
                                      icon: const Icon(
                                        Icons.message_rounded,
                                        color: _accent,
                                      ),
                                      onPressed: () => _openChat(user['uid']),
                                    ),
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
        ),
      ),
    );
  }
}

// — Boş ekran bileşeni
// --- YENİ (DÜZELTİLMİŞ) ---
class _EmptyState extends StatelessWidget {
  final String text;
  final bool showTopSpace;
  const _EmptyState({required this.text, this.showTopSpace = true});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.only(
          top: showTopSpace ? 32 : 0,
          left: 24,
          right: 24,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.search, size: 64, color: Colors.white70),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
